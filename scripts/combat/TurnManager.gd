class_name TurnManager
extends Node
## Alternating initiative turn order.
## Each round: each side is sorted by Initiative (desc, ties by unit_id); the side with the highest
## single Initiative goes first, then sides alternate one unit at a time. When one side runs out,
## the rest of the other side act in order. Defeated units are dropped; units with a skip_turn
## status are announced and skipped (their statuses still tick at turn end).
## Per turn each unit gets move points (= move range) and actions_per_turn actions.

signal round_started(round_number: int)
signal turn_started(unit: BaseUnit)
signal turn_ended(unit: BaseUnit)
signal battle_ended(winning_team: int)

const PLAYER_TEAM := 0
const ENEMY_TEAM := 1

var status_processor: StatusProcessor
var teams: Dictionary = {PLAYER_TEAM: [] as Array[BaseUnit], ENEMY_TEAM: [] as Array[BaseUnit]}
var round_number: int = 0
var active_unit: BaseUnit
var is_battle_over: bool = false

var _queue: Array[BaseUnit] = []
var _move_points: Dictionary = {}  # BaseUnit -> int
var _actions: Dictionary = {}      # BaseUnit -> int


func setup(players: Array[BaseUnit], enemies: Array[BaseUnit], statuses: StatusProcessor = null) -> void:
	teams[PLAYER_TEAM] = players.duplicate()
	teams[ENEMY_TEAM] = enemies.duplicate()
	status_processor = statuses
	round_number = 0
	active_unit = null
	is_battle_over = false
	_queue.clear()


func start_battle() -> void:
	CombatRules.log_event("=== Battle start ===")
	start_next_turn()


# --- Turn order ---

## Full alternating order for a new round (living units only).
func build_turn_order() -> Array[BaseUnit]:
	var sides: Array = []
	for team: int in [PLAYER_TEAM, ENEMY_TEAM]:
		var alive: Array[BaseUnit] = []
		for u: BaseUnit in teams[team]:
			if is_instance_valid(u) and not u.is_defeated():
				alive.append(u)
		alive.sort_custom(_sort_by_initiative)
		sides.append(alive)
	var players: Array[BaseUnit] = sides[0]
	var enemies: Array[BaseUnit] = sides[1]
	var first: Array[BaseUnit] = players
	var second: Array[BaseUnit] = enemies
	if players.is_empty() or (not enemies.is_empty() and enemies[0].get_initiative() > players[0].get_initiative()):
		first = enemies
		second = players
	var order: Array[BaseUnit] = []
	for i in maxi(first.size(), second.size()):
		if i < first.size():
			order.append(first[i])
		if i < second.size():
			order.append(second[i])
	return order


func _sort_by_initiative(a: BaseUnit, b: BaseUnit) -> bool:
	var ia := a.get_initiative()
	var ib := b.get_initiative()
	return ia > ib if ia != ib else a.unit_id < b.unit_id


## Units still waiting to act this round.
func get_remaining_queue() -> Array[BaseUnit]:
	return _queue.duplicate()


# --- Turn flow ---

func start_next_turn() -> void:
	while true:
		if check_battle_over():
			return
		if _queue.is_empty():
			round_number += 1
			_queue = build_turn_order()
			var ids: Array[String] = []
			for u in _queue:
				ids.append("%s(%d)" % [u.unit_id, u.get_initiative()])
			CombatRules.log_event("--- Round %d — order: %s ---" % [round_number, ", ".join(ids)])
			var bus := CombatRules.event_bus()
			if bus:
				bus.round_started.emit(round_number, ids)
			round_started.emit(round_number)
		var next: BaseUnit = _queue.pop_front()
		if next == null or not is_instance_valid(next) or next.is_defeated():
			continue
		start_turn(next)
		return


func start_turn(unit: BaseUnit) -> void:
	active_unit = unit
	_move_points[unit] = unit.get_move_range()
	_actions[unit] = int(CombatRules.rule("actions_per_turn", 1))
	_expire_buffs(unit)
	var regen := int(CombatRules.rule("qi_regen_per_turn", 0))
	if regen > 0:
		unit.restore_qi(regen)

	var bus := CombatRules.event_bus()
	if bus:
		bus.turn_started.emit(round_number, unit.unit_id, unit.team == PLAYER_TEAM)
	if bus:
		var order_ids: Array[String] = [unit.unit_id]
		for u in _queue:
			if is_instance_valid(u) and not u.is_defeated():
				order_ids.append(u.unit_id)
		bus.turn_order_changed.emit(order_ids, unit.unit_id)
	CombatRules.log_event("%s's turn (%s) — MP %d, Qi %d/%d" % [unit.display_name,
		"player" if unit.team == PLAYER_TEAM else "enemy", _move_points[unit], unit.current_qi, unit.max_qi])
	turn_started.emit(unit)

	var reason := get_skip_reason(unit)
	if reason != "":
		_move_points[unit] = 0
		_actions[unit] = 0
		if bus:
			bus.turn_skipped.emit(unit.unit_id, reason)
		CombatRules.log_event("%s's turn is skipped (%s)" % [unit.display_name, reason])
		_end_turn_if_active.call_deferred(unit)


## Ends the active unit's turn: statuses tick / expire, then the next unit starts.
func end_current_turn() -> void:
	if active_unit == null or is_battle_over:
		return
	var unit := active_unit
	active_unit = null
	if status_processor and is_instance_valid(unit) and not unit.is_defeated():
		status_processor.process_turn_end(unit)
	var bus := CombatRules.event_bus()
	if bus:
		bus.turn_ended.emit(round_number, unit.unit_id)
	turn_ended.emit(unit)
	start_next_turn()


func _end_turn_if_active(unit: BaseUnit) -> void:
	if active_unit == unit:
		end_current_turn()


## "" if the unit may act, otherwise why its turn is skipped.
func get_skip_reason(unit: BaseUnit) -> String:
	if unit.is_defeated():
		return "defeated"
	if status_processor and status_processor.has_flag(unit, "skip_turn"):
		var ids: Array[String] = []
		for sid: String in unit.statuses:
			if bool(status_processor.get_status_data(sid).get("skip_turn", false)):
				ids.append(sid)
		return "status: " + ", ".join(ids)
	return ""


## Buffs from the unit's own skills last until the start of its next turn(s).
func _expire_buffs(unit: BaseUnit) -> void:
	var changed := false
	for key: String in unit.buffs.keys():
		var turns := int(unit.buffs[key]["turns"]) - 1
		if turns <= 0:
			unit.buffs.erase(key)
			changed = true
		else:
			unit.buffs[key]["turns"] = turns
	if changed:
		unit.refresh_label()


## Ends the battle if a side has no living units. Returns true if the battle is over.
func check_battle_over() -> bool:
	if is_battle_over:
		return true
	for team: int in [PLAYER_TEAM, ENEMY_TEAM]:
		var alive := false
		for u: BaseUnit in teams[team]:
			if is_instance_valid(u) and not u.is_defeated():
				alive = true
				break
		if not alive:
			is_battle_over = true
			active_unit = null
			var winner := ENEMY_TEAM if team == PLAYER_TEAM else PLAYER_TEAM
			CombatRules.log_event("=== Battle over — %s ===" % ("VICTORY" if winner == PLAYER_TEAM else "DEFEAT"))
			var bus := CombatRules.event_bus()
			if bus:
				bus.battle_ended.emit(winner)
			battle_ended.emit(winner)
			return true
	return false


# --- Per-turn resources ---

func is_active(unit: BaseUnit) -> bool:
	return unit != null and unit == active_unit


func is_player_turn() -> bool:
	return active_unit != null and active_unit.team == PLAYER_TEAM


func get_move_points(unit: BaseUnit) -> int:
	return int(_move_points.get(unit, 0))


func spend_move_points(unit: BaseUnit, amount: int) -> void:
	_move_points[unit] = maxi(0, get_move_points(unit) - amount)


func can_act(unit: BaseUnit) -> bool:
	return is_active(unit) and int(_actions.get(unit, 0)) > 0 and not unit.is_defeated()


func consume_action(unit: BaseUnit) -> void:
	_actions[unit] = maxi(0, int(_actions.get(unit, 0)) - 1)
