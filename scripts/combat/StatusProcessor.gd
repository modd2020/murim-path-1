class_name StatusProcessor
extends Node
## Applies, queries, ticks and expires status effects. Behaviour is driven purely by keys in
## statuses.json, so Phase 1 works through generic rules:
##   bleed    — tick_dmg_percent_max_hp at turn end, move_penalty_dmg after each move action
##   fracture — disable_parry / disable_counter flags (read by SkillExecutor / CombatRules)
##   blinded  — accuracy_mult and range_penalty (read by SkillExecutor)
##   weakened — physical_dmg_mult (read by SkillExecutor)
## Durations count down at the end of the afflicted unit's own turn; at 0 the status is removed.

const PHASE_1_STATUSES: Array[String] = ["bleed", "fracture", "blinded", "weakened"]

@export var rng_seed: int = 0  ## 0 = random seed.

var rng := RandomNumberGenerator.new()
## -1 = roll normally, 0 = every chance roll fails, 1 = every roll succeeds (tests / debugging).
var debug_force_roll: int = -1


func _ready() -> void:
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()


func roll_percent(chance: float) -> bool:
	if debug_force_roll >= 0:
		return debug_force_roll == 1
	return rng.randf() * 100.0 < chance


func get_status_data(status_id: String) -> Dictionary:
	var dm := CombatRules.data_manager()
	return dm.get_status_data(status_id) if dm else {}


## Chance (%) that `skill` inflicts its status on `defender` (CLAUDE.md status formula).
func get_inflict_chance(attacker: BaseUnit, defender: BaseUnit, skill: Dictionary) -> float:
	var status := get_status_data(String(skill.get("status_id", "")))
	return attacker.stats.calculate_skill_status_chance(skill, status, attacker.class_data,
		defender.stats, defender.class_data)


## Rolls the skill's status against the defender's resistance. `guaranteed` skips the roll
## (e.g. backstab_guaranteed_status). Returns true if applied.
func try_inflict(attacker: BaseUnit, defender: BaseUnit, skill: Dictionary, guaranteed: bool = false) -> bool:
	var status_id := String(skill.get("status_id", ""))
	if status_id == "" or defender.is_defeated():
		return false
	if get_status_data(status_id).is_empty():
		push_warning("StatusProcessor: unknown status '%s' on skill '%s'" % [status_id, skill.get("id", "?")])
		return false
	var chance := 100.0 if guaranteed else get_inflict_chance(attacker, defender, skill)
	if guaranteed or roll_percent(chance):
		apply_status(defender, status_id, attacker.unit_id)
		CombatRules.log_event("%s inflicts %s on %s (%s)" % [attacker.display_name, status_id,
			defender.display_name, "guaranteed" if guaranteed else "%.0f%% chance" % chance])
		return true
	var bus := CombatRules.event_bus()
	if bus:
		bus.status_resisted.emit(defender.unit_id, status_id, chance)
	CombatRules.log_event("%s resists %s (%.0f%% chance)" % [defender.display_name, status_id, chance])
	return false


## Applies (or refreshes to the longer duration) a status without rolling.
func apply_status(unit: BaseUnit, status_id: String, source_id: String = "") -> bool:
	var data := get_status_data(status_id)
	if data.is_empty() or unit.is_defeated():
		return false
	var duration := int(data.get("duration", 1))
	if unit.statuses.has(status_id):
		duration = maxi(duration, int(unit.statuses[status_id]["turns"]))
	unit.statuses[status_id] = {"turns": duration, "source_id": source_id}
	unit.refresh_label()
	var bus := CombatRules.event_bus()
	if bus:
		bus.status_applied.emit(unit.unit_id, status_id, duration)
	return true


func remove_status(unit: BaseUnit, status_id: String) -> void:
	if not unit.statuses.has(status_id):
		return
	unit.statuses.erase(status_id)
	unit.refresh_label()
	var bus := CombatRules.event_bus()
	if bus:
		bus.status_removed.emit(unit.unit_id, status_id)
	CombatRules.log_event("%s is no longer affected by %s" % [unit.display_name, status_id])


func clear_all(unit: BaseUnit) -> void:
	for sid: String in unit.statuses.keys():
		remove_status(unit, sid)


# --- Queries used by other systems ---

## True if any active status has `flag` set to true (e.g. disable_parry, disable_counter, skip_turn).
func has_flag(unit: BaseUnit, flag: String) -> bool:
	for sid: String in unit.statuses:
		if bool(get_status_data(sid).get(flag, false)):
			return true
	return false


## Product of `key` across active statuses (default 1.0), e.g. physical_dmg_mult, accuracy_mult.
func get_multiplier(unit: BaseUnit, key: String) -> float:
	var m := 1.0
	for sid: String in unit.statuses:
		var data := get_status_data(sid)
		if data.has(key):
			m *= float(data[key])
	return m


## Sum of `key` across active statuses (default 0), e.g. range_penalty, move_penalty_dmg.
func get_sum(unit: BaseUnit, key: String) -> float:
	var s := 0.0
	for sid: String in unit.statuses:
		s += float(get_status_data(sid).get(key, 0.0))
	return s


# --- Timed processing ---

## Call once after a unit finishes a move action (bleed: move_penalty_dmg).
func on_unit_moved(unit: BaseUnit, tiles_moved: int) -> int:
	if tiles_moved <= 0 or unit.is_defeated():
		return 0
	var dmg := roundi(get_sum(unit, "move_penalty_dmg"))
	if dmg > 0:
		unit.apply_hp_delta(-dmg)
		CombatRules.log_event("%s takes %d damage from moving while bleeding" % [unit.display_name, dmg])
	return dmg


## End of the unit's own turn: damage-over-time ticks, then durations count down and expire.
func process_turn_end(unit: BaseUnit) -> void:
	for sid: String in unit.statuses.keys():
		if unit.is_defeated():
			return
		var data := get_status_data(sid)
		var dmg := 0
		if data.has("tick_dmg_percent_max_hp"):
			dmg += maxi(1, roundi(float(data["tick_dmg_percent_max_hp"]) * unit.max_hp))
		dmg += int(data.get("tick_dmg_flat", 0))
		if dmg > 0:
			unit.apply_hp_delta(-dmg)
			CombatRules.log_event("%s takes %d %s damage" % [unit.display_name, dmg, sid])
	if unit.is_defeated():
		return
	for sid: String in unit.statuses.keys():
		var turns := int(unit.statuses[sid]["turns"]) - 1
		if turns <= 0:
			remove_status(unit, sid)
		else:
			unit.statuses[sid]["turns"] = turns
	unit.refresh_label()
