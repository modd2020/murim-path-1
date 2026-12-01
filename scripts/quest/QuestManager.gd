extends Node
## Quest log (Sprint 6). Autoload. Quest data comes from quests.json (DataManager); this node only
## keeps per-quest state and listens to EventBus to move objectives forward:
##   enemy_defeated        -> defeat_enemy
##   band_resources_updated -> collect_item (bag count), buy_intel (known intel), world_flag
##   meridian_breakthrough_result -> reach_meridian_stage
## Announces quest_accepted / quest_progress_updated / quest_completed / quest_turned_in.
## Rewards are paid through EconomyManager (money) and PartyManager (items, factions, flags).

const LOCKED := "locked"        ## prerequisites not met
const AVAILABLE := "available"  ## can be accepted
const ACTIVE := "active"        ## accepted, objectives in progress
const READY := "ready"          ## every objective met — turn in for rewards
const TURNED_IN := "turned_in"  ## finished, rewards paid

## quest_id -> {"state": String, "progress": Array[int]} for quests that were accepted.
var quest_states: Dictionary = {}


func _ready() -> void:
	var bus := _bus()
	if bus:
		bus.enemy_defeated.connect(_on_enemy_defeated)
		bus.band_resources_updated.connect(refresh_progress)
		bus.meridian_breakthrough_result.connect(_on_breakthrough_result)
		bus.world_flag_changed.connect(_on_world_flag_changed)


func _dm() -> Node:
	return get_node("/root/DataManager")


func _party() -> Node:
	return get_node("/root/PartyManager")


func _bus() -> Node:
	return get_node_or_null("/root/EventBus")


func reset() -> void:
	quest_states.clear()


# --- Queries ---

func get_state(quest_id: String) -> String:
	if quest_states.has(quest_id):
		return String(quest_states[quest_id]["state"])
	var q: Dictionary = _dm().get_quest_data(quest_id)
	if q.is_empty():
		return LOCKED
	for pre: Variant in q.get("prerequisites", []):
		if get_state(String(pre)) != TURNED_IN:
			return LOCKED
	return AVAILABLE


## [current, required] for one objective.
func get_objective_progress(quest_id: String, index: int) -> Array[int]:
	var q: Dictionary = _dm().get_quest_data(quest_id)
	var objs: Array = q.get("objectives", [])
	if index < 0 or index >= objs.size():
		return [0, 0]
	var required := int(objs[index].get("count", 1))
	return [mini(_current_value(quest_id, index, objs[index]), required), required]


func is_objectives_met(quest_id: String) -> bool:
	var objs: Array = _dm().get_quest_data(quest_id).get("objectives", [])
	for i in objs.size():
		var pr := get_objective_progress(quest_id, i)
		if pr[0] < pr[1]:
			return false
	return true


func get_quests_in_state(state: String) -> Array[String]:
	var out: Array[String] = []
	for q in _dm().get_all_quests():
		if get_state(String(q["id"])) == state:
			out.append(String(q["id"]))
	return out


# --- Actions ---

func accept_quest(quest_id: String) -> Dictionary:
	var q: Dictionary = _dm().get_quest_data(quest_id)
	if q.is_empty():
		return _result(false, "ไม่มีภารกิจ %s" % quest_id)
	var state := get_state(quest_id)
	if state != AVAILABLE:
		return _result(false, "รับภารกิจ '%s' ไม่ได้ (สถานะ: %s)" % [_name(q), state])
	var progress: Array[int] = []
	for o: Variant in q.get("objectives", []):
		progress.append(0)
	quest_states[quest_id] = {"state": ACTIVE, "progress": progress}
	var bus := _bus()
	if bus:
		bus.quest_accepted.emit(quest_id)
	refresh_progress()  # bag / intel / stage objectives may already be met
	return _result(true, "รับภารกิจ '%s' จาก%s" % [_name(q), String(q.get("giver_th", ""))])


## Generic progress hook (battle, scripts, debug): adds amount to every active objective of
## objective_type whose target matches.
func report_progress(objective_type: String, target: String, amount: int = 1) -> void:
	for quest_id: String in quest_states.keys():
		if String(quest_states[quest_id]["state"]) != ACTIVE:
			continue
		var objs: Array = _dm().get_quest_data(quest_id).get("objectives", [])
		for i in objs.size():
			var o: Dictionary = objs[i]
			if String(o.get("type", "")) == objective_type and String(o.get("target", "")) == target:
				var prog: Array = quest_states[quest_id]["progress"]
				var before := mini(int(prog[i]), int(o.get("count", 1)))
				prog[i] = int(prog[i]) + amount
				var after := mini(int(prog[i]), int(o.get("count", 1)))
				if after != before:
					_emit_progress(quest_id, i, after, int(o.get("count", 1)))
		_check_ready(quest_id)


## Re-evaluates objectives that are read from the band state (items, intel, stage, flags).
func refresh_progress() -> void:
	for quest_id: String in quest_states.keys():
		var st: Dictionary = quest_states[quest_id]
		if String(st["state"]) not in [ACTIVE, READY]:
			continue
		var objs: Array = _dm().get_quest_data(quest_id).get("objectives", [])
		var prog: Array = st["progress"]
		for i in objs.size():
			var o: Dictionary = objs[i]
			if String(o.get("type", "")) == "defeat_enemy":
				continue
			var now := mini(_current_value(quest_id, i, o), int(o.get("count", 1)))
			if now != int(prog[i]):
				prog[i] = now
				_emit_progress(quest_id, i, now, int(o.get("count", 1)))
		# Selling a collected item can drop a READY quest back to ACTIVE.
		if String(st["state"]) == READY and not is_objectives_met(quest_id):
			st["state"] = ACTIVE
		_check_ready(quest_id)


## Pays the rewards (quests.json) and closes the quest. Collect objectives with consume=true take
## the items from the bag.
func turn_in_quest(quest_id: String) -> Dictionary:
	var q: Dictionary = _dm().get_quest_data(quest_id)
	if q.is_empty():
		return _result(false, "ไม่มีภารกิจ %s" % quest_id)
	refresh_progress()
	if get_state(quest_id) != READY:
		return _result(false, "ภารกิจ '%s' ยังไม่สำเร็จ" % _name(q))
	var p := _party()
	for o: Variant in q.get("objectives", []):
		if String(o.get("type", "")) == "collect_item" and bool(o.get("consume", false)):
			if not p.remove_item(String(o["target"]), int(o.get("count", 1))):
				return _result(false, "ของที่ต้องส่งไม่ครบ")
	quest_states[quest_id]["state"] = TURNED_IN
	var rewards: Dictionary = q.get("rewards", {})
	var econ := get_node("/root/EconomyManager")
	var lines: Array[String] = []
	if rewards.has("money"):
		econ.add_money(rewards["money"])
		lines.append(econ.format_money(econ.to_copper(rewards["money"])))
	var items: Dictionary = rewards.get("items", {})
	for item_id: String in items:
		p.add_item(item_id, int(items[item_id]))
		lines.append("%s x%d" % [String(_dm().get_item_data(item_id).get("name_th", item_id)), int(items[item_id])])
	var factions: Dictionary = rewards.get("faction", {})
	for fid: String in factions:
		var d: int = p.change_faction_relation(fid, int(factions[fid]))
		lines.append("%s %+d" % [String(_dm().get_faction_data(fid).get("name_th", fid)), d])
	var flags: Dictionary = rewards.get("world_flags", {})
	for flag: String in flags:
		p.set_world_flag(flag, flags[flag])
	var bus := _bus()
	if bus:
		bus.quest_turned_in.emit(quest_id, rewards.duplicate(true))
	return _result(true, "ส่งภารกิจ '%s' สำเร็จ · รางวัล: %s" % [_name(q), ", ".join(lines)], {"rewards": rewards})


# --- Save data ---

func to_save_dict() -> Dictionary:
	return quest_states.duplicate(true)


func load_save_dict(d: Dictionary) -> void:
	quest_states.clear()
	for quest_id: Variant in d.keys():
		if _dm().get_quest_data(String(quest_id)).is_empty():
			continue  # quest removed from the data
		var entry: Dictionary = d[quest_id]
		var progress: Array[int] = []
		for v: Variant in entry.get("progress", []):
			progress.append(int(v))
		var objs: Array = _dm().get_quest_data(String(quest_id)).get("objectives", [])
		progress.resize(objs.size())
		var state := String(entry.get("state", ACTIVE))
		if state not in [ACTIVE, READY, TURNED_IN]:
			state = ACTIVE
		quest_states[String(quest_id)] = {"state": state, "progress": progress}


# --- Internals ---

func _current_value(quest_id: String, index: int, o: Dictionary) -> int:
	var p := _party()
	var target := String(o.get("target", ""))
	match String(o.get("type", "")):
		"defeat_enemy":
			if quest_states.has(quest_id):
				return int(quest_states[quest_id]["progress"][index])
			return 0
		"collect_item":
			return p.get_item_count(target)
		"buy_intel":
			return 1 if p.knows_intel(target) else 0
		"reach_meridian_stage":
			var m: UnitStats = p.get_member(target)
			return m.meridian_stage if m else 0
		"world_flag":
			return 1 if bool(p.get_world_flag(target, false)) else 0
	return 0


func _check_ready(quest_id: String) -> void:
	var st: Dictionary = quest_states.get(quest_id, {})
	if st.is_empty() or String(st["state"]) != ACTIVE or not is_objectives_met(quest_id):
		return
	st["state"] = READY
	var bus := _bus()
	if bus:
		bus.quest_completed.emit(quest_id)


func _emit_progress(quest_id: String, index: int, current: int, required: int) -> void:
	var bus := _bus()
	if bus:
		bus.quest_progress_updated.emit(quest_id, index, current, required)


func _on_enemy_defeated(enemy_tag: String) -> void:
	report_progress("defeat_enemy", enemy_tag, 1)


func _on_breakthrough_result(_unit_id: String, _success: bool, _new_stage: int) -> void:
	refresh_progress()


func _on_world_flag_changed(_flag: String, _value: Variant) -> void:
	refresh_progress()


func _name(q: Dictionary) -> String:
	return String(q.get("name_th", q.get("id", "?")))


func _result(ok: bool, message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": ok, "message": message}
	out.merge(extra)
	return out
