class_name CampManager
extends Node
## Camp activities (Sprint 5): cooking, weapon maintenance, injury treatment / rest / meditation,
## the Meridian Breakthrough ritual and waiting for nightfall.
## The ONLY place camp gameplay changes UnitStats or band state (PartyManager). UIs call these
## functions and listen to EventBus; every number comes from camp_rules.json / items.json /
## statuses.json / classes.json through DataManager.
## Every activity returns {"ok": bool, "message": String, ...} (ok = the activity took place; the
## ritual also reports "success") and emits
## EventBus.camp_activity_completed(activity_type, message) — refused activities too, so the UI can
## always show why.

const ACT_COOK := "cook"
const ACT_REPAIR := "repair"
const ACT_TREAT := "treat"
const ACT_REST := "rest"
const ACT_MEDITATE := "meditate"
const ACT_MERIDIAN := "meridian"
const ACT_WAIT := "wait"

@export var rng_seed: int = 0  ## 0 = randomize.

var rng := RandomNumberGenerator.new()
## Tests / debugging: >= 0 replaces every percentile roll (0-100). A roll below the chance succeeds.
var debug_roll: float = -1.0
## Tests: queued rolls used first (one per roll), before debug_roll / the RNG.
var debug_rolls: Array[float] = []


func _ready() -> void:
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()


func party() -> Node:
	return get_node("/root/PartyManager")


func dm() -> Node:
	return get_node("/root/DataManager")


func rule(key: String, default_value: Variant = null) -> Variant:
	return dm().get_camp_rule(key, default_value)


func roll_percent() -> float:
	if not debug_rolls.is_empty():
		return debug_rolls.pop_front()
	return debug_roll if debug_roll >= 0.0 else rng.randf_range(0.0, 100.0)


# --- Cooking ---

## Cooks a meal for the whole band: spends rations (+ the meal's ingredients from the bag),
## raises satiety and morale, applies heal / cures and sets the meal's camp_buff.
func cook_meal(meal_id: String) -> Dictionary:
	var p := party()
	var meal: Dictionary = dm().get_item_data(meal_id)
	if meal.is_empty() or String(meal.get("type", "")) != "meal":
		return _done(ACT_COOK, false, "ไม่รู้จักเมนูนี้ (%s)" % meal_id)
	var name := _name(meal)
	var cost := int(meal.get("rations_cost", 0))
	if p.rations < cost:
		return _done(ACT_COOK, false, "เสบียงไม่พอปรุง%s (ต้องใช้ %d มื้อ มีอยู่ %d)" % [name, cost, p.rations])
	var needs_ingredients := bool(meal.get("requires_ingredients", false))
	if needs_ingredients and p.get_item_count(meal_id) <= 0:
		return _done(ACT_COOK, false, "ไม่มีวัตถุดิบสำหรับ%s ในย่าม" % name)

	p.add_rations(-cost)
	if needs_ingredients:
		p.remove_item(meal_id, 1)
	var sat: int = p.change_satiety(int(meal.get("satiety_gain", 0)))
	var mor: int = p.change_morale(int(meal.get("morale_gain", 0)))
	var parts: Array[String] = ["ปรุง%s เสร็จ" % name, "อิ่ม +%d" % sat, "ขวัญ +%d" % mor]
	var heal_pct := float(meal.get("heal_hp_pct", 0.0))
	if heal_pct > 0.0:
		for m: UnitStats in p.roster:
			var cd: Dictionary = p.get_class_data_for(m)
			m.heal_hp(roundi(m.get_max_hp(cd) * heal_pct * _heal_mult(m)), cd)
		parts.append("ฟื้นฟู HP %d%% ทั้งทีม" % roundi(heal_pct * 100.0))
	var cures: Array = meal.get("cures_pending_statuses", [])
	if not cures.is_empty():
		for m: UnitStats in p.roster:
			for s: Variant in cures:
				m.pending_statuses.erase(String(s))
	var buff: Dictionary = meal.get("camp_buff", {})
	if not buff.is_empty():
		var b := buff.duplicate(true)
		b["source_meal"] = meal_id
		p.add_camp_buff(b)
		parts.append("บัฟ: %s" % String(buff.get("name_th", buff.get("id", ""))))
	p.notify_changed()
	return _done(ACT_COOK, true, " · ".join(parts), {"satiety_gain": sat, "morale_gain": mor})


# --- Maintenance ---

## Chance (%) that sharpening / smithing eats an extra piece of material. Higher STR or AGI
## (whichever is better) lowers it.
func get_extra_material_chance(unit: UnitStats) -> float:
	var r: Dictionary = rule("repair", {})
	var t := unit.get_total_stats(_class(unit))
	var best := maxi(int(t["STR"]), int(t["AGI"]))
	var chance := float(r.get("extra_material_base_chance", 40.0)) \
		- float(best - int(r.get("extra_material_stat_pivot", 5))) * float(r.get("extra_material_per_stat_point", 5.0))
	return clampf(chance, float(r.get("extra_material_min_chance", 5.0)), float(r.get("extra_material_max_chance", 60.0)))


## Restores weapon_durability with a repair material. If the roll says an extra piece is used
## and the bag has none left, the repair only restores half.
func repair_equipment(unit: UnitStats, repair_item_id: String) -> Dictionary:
	var p := party()
	if unit == null:
		return _done(ACT_REPAIR, false, "ยังไม่ได้เลือกสมาชิก")
	var item: Dictionary = dm().get_item_data(repair_item_id)
	if item.is_empty() or String(item.get("type", "")) != "repair_material":
		return _done(ACT_REPAIR, false, "%s ใช้ซ่อมอาวุธไม่ได้" % repair_item_id)
	if p.get_item_count(repair_item_id) <= 0:
		return _done(ACT_REPAIR, false, "ไม่มี%sในย่าม" % _name(item))
	var max_dur := int((rule("repair", {}) as Dictionary).get("max_durability", 100))
	if unit.weapon_durability >= max_dur:
		return _done(ACT_REPAIR, false, "อาวุธของ %s ยังคมกริบ ไม่ต้องซ่อม" % _unit_name(unit))

	var chance := get_extra_material_chance(unit)
	var extra := roll_percent() < chance
	var amount := int(item.get("repair_amount", 0))
	p.remove_item(repair_item_id, 1)
	var note := ""
	if extra:
		if p.remove_item(repair_item_id, 1):
			note = " (มือพลาด ใช้%sเพิ่มอีก 1)" % _name(item)
		else:
			amount = floori(amount / 2.0)
			note = " (วัสดุไม่พอ ซ่อมได้เพียงครึ่งเดียว)"
	var old := unit.weapon_durability
	unit.weapon_durability = mini(max_dur, unit.weapon_durability + amount)
	p.notify_changed()
	return _done(ACT_REPAIR, true, "%s ซ่อมอาวุธด้วย%s ความทนทาน %d → %d%s" % [
		_unit_name(unit), _name(item), old, unit.weapon_durability, note],
		{"extra_used": extra, "extra_chance": chance, "restored": unit.weapon_durability - old})


# --- Treatment, rest, meditation ---

## Uses a herbal medicine on the matching lingering injuries. Nothing is used up if the
## medicine cures none of the unit's injuries.
func treat_injury(unit: UnitStats, medicine_id: String) -> Dictionary:
	var p := party()
	if unit == null:
		return _done(ACT_TREAT, false, "ยังไม่ได้เลือกสมาชิก")
	var med: Dictionary = dm().get_item_data(medicine_id)
	if med.is_empty() or String(med.get("type", "")) != "medicine":
		return _done(ACT_TREAT, false, "%s ไม่ใช่ยารักษาอาการบาดเจ็บ" % medicine_id)
	if p.get_item_count(medicine_id) <= 0:
		return _done(ACT_TREAT, false, "ไม่มี%sในย่าม" % _name(med))
	var cures: Array = med.get("cures_injuries", [])
	var matching := cures.filter(func(id: Variant) -> bool: return unit.has_injury(String(id)))
	if matching.is_empty():
		return _done(ACT_TREAT, false, "%s ไม่มีอาการที่%sรักษาได้" % [_unit_name(unit), _name(med)])
	p.remove_item(medicine_id, 1)
	var removed := unit.remove_injuries(matching)
	var names: Array[String] = []
	for id in removed:
		names.append(String(dm().get_status_data(id).get("name_th", id)))
	p.notify_changed()
	return _done(ACT_TREAT, true, "%s ใช้%s หายจาก: %s" % [_unit_name(unit), _name(med), ", ".join(names)],
		{"removed": removed})


## Rest: restores rest.hp_pct of Max HP (reduced by lingering injuries' heal_received_mult) and
## rest.qi_pct of Max Qi. Once per member per day/night when rest_once_per_period is on.
func rest_unit(unit: UnitStats) -> Dictionary:
	return _recover(unit, ACT_REST, rule("rest", {}), "พักผ่อน")


## Meditation (circulating Qi): restores meditate.qi_pct of Max Qi and clears qi_dispersed.
## Shares the once-per-period limit with rest.
func meditate(unit: UnitStats) -> Dictionary:
	return _recover(unit, ACT_MEDITATE, rule("meditate", {}), "นั่งสมาธิเดินลมปราณ")


func _recover(unit: UnitStats, act: String, cfg: Dictionary, verb: String) -> Dictionary:
	var p := party()
	if unit == null:
		return _done(act, false, "ยังไม่ได้เลือกสมาชิก")
	if bool(rule("rest_once_per_period", true)) and p.has_rested(unit):
		return _done(act, false, "%s พักไปแล้วใน%sนี้ ต้องรอให้เวลาผ่านไป" % [_unit_name(unit), _period_name()])
	var cd := _class(unit)
	var hp := unit.heal_hp(roundi(unit.get_max_hp(cd) * float(cfg.get("hp_pct", 0.0)) * _heal_mult(unit)), cd)
	var qi := unit.change_qi(roundi(unit.get_max_qi(cd) * float(cfg.get("qi_pct", 0.0))), cd)
	for s: Variant in cfg.get("clears_pending_statuses", []):
		unit.pending_statuses.erase(String(s))
	p.mark_rested(unit)
	return _done(act, true, "%s %s · HP +%d · Qi +%d" % [_unit_name(unit), verb, hp, qi], {"hp": hp, "qi": qi})


## Lingering injuries with heal_received_mult (statuses.json) weaken all out-of-battle healing.
func _heal_mult(unit: UnitStats) -> float:
	var mult := 1.0
	for id in unit.lingering_injuries:
		mult *= float(dm().get_status_data(id).get("heal_received_mult", 1.0))
	return mult


# --- Meridian Breakthrough ritual ---

## Another roster member strong enough to guide the Qi (meridian.supporter_min_stage).
func has_eligible_supporter(unit: UnitStats) -> bool:
	var min_stage := int((rule("meridian", {}) as Dictionary).get("supporter_min_stage", 1))
	for m: UnitStats in party().roster:
		if m != unit and m.meridian_stage >= min_stage:
			return true
	return false


## Success chance and its parts, for the UI preview and the ritual itself:
## {chance, base, stat, injury, herb, supporter, buff, night, max_stage_reached}.
func get_breakthrough_chance(unit: UnitStats, herb_item_id: String = "", has_qi_supporter: bool = false) -> Dictionary:
	var r: Dictionary = rule("meridian", {})
	var bases: Array = r.get("stage_base_chance", [])
	var out := {"chance": 0.0, "base": 0.0, "stat": 0.0, "injury": 0.0, "herb": 0.0, "supporter": 0.0,
		"buff": 0.0, "night": 0.0, "max_stage_reached": true}
	if unit == null or unit.meridian_stage >= int(r.get("max_stage", 3)) or unit.meridian_stage >= bases.size():
		return out
	out["max_stage_reached"] = false
	out["base"] = float(bases[unit.meridian_stage])
	var stat := unit.get_stat_value(String(r.get("scaling_stat", "INT")), _class(unit))
	out["stat"] = (stat - float(r.get("stat_pivot", 5))) * float(r.get("per_stat_point", 2.0))
	if unit.has_injury("internal_injury"):
		out["injury"] = -float(r.get("internal_injury_penalty", 30.0))
	if herb_item_id != "":
		var herb: Dictionary = dm().get_item_data(herb_item_id)
		if String(herb.get("type", "")) == "breakthrough_herb":
			out["herb"] = float(herb.get("breakthrough_bonus", 0.0))
	if has_qi_supporter and has_eligible_supporter(unit):
		out["supporter"] = float(r.get("qi_supporter_bonus", 15.0))
	out["buff"] = party().get_camp_buff_sum("breakthrough_bonus")
	if party().is_night:
		out["night"] = float(r.get("night_bonus", 0.0))
	var total: float = out["base"] + out["stat"] + out["injury"] + out["herb"] + out["supporter"] + out["buff"] + out["night"]
	out["chance"] = clampf(total, float(r.get("min_chance", 5.0)), float(r.get("max_chance", 95.0)))
	return out


## The 4-stage ritual (stage 0 -> 3). Needs meridian.min_qi_pct of Max Qi; the herb (if any) is
## consumed either way. Success: meridian_stage + 1 and Max Qi recalculated (lifts the Novice cap).
## Failure: qi_dispersed (instant Qi loss) or, on a backlash roll, berserk — both recorded in
## pending_statuses for the next battle.
func attempt_meridian_breakthrough(unit: UnitStats, herb_item_id: String, has_qi_supporter: bool) -> Dictionary:
	var p := party()
	var r: Dictionary = rule("meridian", {})
	if unit == null:
		return _done(ACT_MERIDIAN, false, "ยังไม่ได้เลือกสมาชิก")
	var max_stage := int(r.get("max_stage", 3))
	if unit.meridian_stage >= max_stage:
		return _done(ACT_MERIDIAN, false, "%s ทะลวงชีพจรครบ %d ขั้นแล้ว" % [_unit_name(unit), max_stage])
	var cd := _class(unit)
	unit.clamp_vitals(cd)
	var need := ceili(unit.get_max_qi(cd) * float(r.get("min_qi_pct", 0.5)))
	if unit.current_qi < need:
		return _done(ACT_MERIDIAN, false, "ลมปราณของ %s ไม่พอเข้าพิธี (ต้องมี Qi %d มีอยู่ %d) — ลองนั่งสมาธิก่อน" % [
			_unit_name(unit), need, unit.current_qi])
	if herb_item_id != "":
		var herb: Dictionary = dm().get_item_data(herb_item_id)
		if String(herb.get("type", "")) != "breakthrough_herb":
			return _done(ACT_MERIDIAN, false, "%s ใช้ในพิธีทะลวงชีพจรไม่ได้" % herb_item_id)
		if p.get_item_count(herb_item_id) <= 0:
			return _done(ACT_MERIDIAN, false, "ไม่มี%sในย่าม" % _name(herb))

	var odds := get_breakthrough_chance(unit, herb_item_id, has_qi_supporter)
	if herb_item_id != "":
		p.remove_item(herb_item_id, 1)
	var roll := roll_percent()
	var bus := get_node_or_null("/root/EventBus")
	var result := {"chance": odds["chance"], "roll": roll, "odds": odds}
	if roll < float(odds["chance"]):
		var adv := unit.advance_meridian_stage(cd, max_stage)
		var unlocked := _unlocked_classes(unit, int(adv["new_stage"]))
		p.notify_changed()
		if bus:
			bus.meridian_breakthrough_result.emit(unit.unit_id, true, unit.meridian_stage)
			bus.meridian_breakthrough_completed.emit(unit.unit_id, unit.meridian_stage, unlocked)
		result.merge({"success": true, "new_stage": unit.meridian_stage, "old_max_qi": adv["old_max_qi"],
			"new_max_qi": adv["new_max_qi"], "unlocked_class_ids": unlocked})
		var msg := "ทะลวงชีพจรสำเร็จ! %s ขึ้นขั้นที่ %d · Max Qi %d → %d (โอกาส %d%%)" % [
			_unit_name(unit), unit.meridian_stage, adv["old_max_qi"], adv["new_max_qi"], roundi(odds["chance"])]
		if not unlocked.is_empty():
			msg += " · ปลดล็อกสายวิชาใหม่ %d สาย" % unlocked.size()
		return _done(ACT_MERIDIAN, true, msg, result)

	var fail: Dictionary = r.get("failure_statuses", {})
	var backlash := roll_percent() < float(r.get("failure_berserk_chance", 35.0))
	var status_id := String(fail.get("backlash" if backlash else "default", "qi_dispersed"))
	var status: Dictionary = dm().get_status_data(status_id)
	var qi_lost := -unit.change_qi(-int(status.get("instant_qi_loss", 0)), cd)
	if not unit.pending_statuses.has(status_id):
		unit.pending_statuses.append(status_id)
	p.notify_changed()
	if bus:
		bus.meridian_breakthrough_result.emit(unit.unit_id, false, unit.meridian_stage)
	result.merge({"success": false, "new_stage": unit.meridian_stage, "status_id": status_id, "qi_lost": qi_lost})
	var fail_msg := "ทะลวงชีพจรล้มเหลว (โอกาส %d%%) · %s ติดสถานะ %s" % [roundi(odds["chance"]), _unit_name(unit),
		String(status.get("name_th", status_id))]
	if qi_lost > 0:
		fail_msg += " · เสีย Qi %d" % qi_lost
	return _done(ACT_MERIDIAN, true, fail_msg, result)  # the ritual happened; result.success says how it went


## Next classes of the unit's class whose meridian_stage_req is now met.
func _unlocked_classes(unit: UnitStats, stage: int) -> Array[String]:
	var out: Array[String] = []
	for cid: Variant in _class(unit).get("next_classes", []):
		var c: Dictionary = dm().get_class_data(String(cid))
		if not c.is_empty() and int(c.get("meridian_stage_req", 99)) <= stage:
			out.append(String(cid))
	return out


# --- Time ---

## Lets time pass: day -> night (or night -> dawn). Eats wait.rations_cost rations and some
## satiety; with no rations left the band goes hungry and loses morale instead.
## Emits EventBus.time_of_day_changed through PartyManager.set_night.
func wait_until_night() -> Dictionary:
	var p := party()
	var w: Dictionary = rule("wait", {})
	var cost := int(w.get("rations_cost", 1))
	var parts: Array[String] = []
	var to_night: bool = not p.is_night
	parts.append("ยามวิกาลมาเยือน กองไฟลุกโชน" if to_night else "รุ่งสางแล้ว ฟ้าเริ่มสว่าง")
	if p.add_rations(-cost):
		parts.append("ใช้เสบียง %d มื้อ" % cost)
	else:
		var lost: int = -p.change_morale(-int(w.get("starving_morale_loss", 10)))
		parts.append("เสบียงหมด! ทุกคนหิวโหย ขวัญ -%d" % lost)
	p.change_satiety(-int(w.get("satiety_loss", 0)))
	p.set_night(to_night)
	return _done(ACT_WAIT, true, " · ".join(parts), {"is_night": p.is_night})


# --- Helpers ---

func _class(unit: UnitStats) -> Dictionary:
	return dm().get_class_data(unit.class_id)


func _name(item: Dictionary) -> String:
	return String(item.get("name_th", item.get("id", "?")))


func _unit_name(unit: UnitStats) -> String:
	return unit.display_name if unit.display_name != "" else unit.unit_id


func _period_name() -> String:
	return "คืน" if party().is_night else "วัน"


func _done(act: String, ok: bool, message: String, extra: Dictionary = {}) -> Dictionary:
	var bus := get_node_or_null("/root/EventBus")
	if bus:
		bus.camp_activity_completed.emit(act, message)
	var out := {"ok": ok, "message": message, "activity": act}
	out.merge(extra)
	return out
