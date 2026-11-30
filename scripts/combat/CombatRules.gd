class_name CombatRules
extends RefCounted
## Stateless tactical rules shared by TurnManager / SkillExecutor / UI:
## - Engagement: enemies within engagement_range (Manhattan) of each other are "engaged".
## - Opportunity Attack: leaving a cell adjacent to an enemy, to a cell no longer adjacent to it,
##   gives that enemy one free attack per move (unless the mover has an ignore_opportunity_attack
##   buff, or the enemy can't counter — e.g. fracture's disable_counter).
## - Backstab: attacker stands behind the target's facing (angle >= backstab_min_angle_deg).
## All numbers come from combat_rules.json via DataManager.


# --- Data / logging helpers ---

static func _root() -> Window:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root if tree else null


static func data_manager() -> Node:
	var r := _root()
	return r.get_node_or_null("DataManager") if r else null


static func event_bus() -> Node:
	var r := _root()
	return r.get_node_or_null("EventBus") if r else null


static func rule(key: String, default_value: Variant = null) -> Variant:
	var dm := data_manager()
	return dm.get_combat_rule(key, default_value) if dm else default_value


## Prints a combat log line and broadcasts it on EventBus.combat_log (for HUD / tests).
static func log_event(message: String) -> void:
	print("[Combat] ", message)
	var bus := event_bus()
	if bus:
		bus.combat_log.emit(message)


# --- Engagement ---

static func are_enemies(a: BaseUnit, b: BaseUnit) -> bool:
	return a != null and b != null and a.team != b.team


## Living enemies of `unit` within engagement range of `at_cell`.
static func get_adjacent_enemies(unit: BaseUnit, at_cell: Vector2i, grid: BattleGrid) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	var reach := int(rule("engagement_range", 1))
	for c in grid.get_cells_in_range(at_cell, 1, reach):
		var other := grid.get_occupant(c) as BaseUnit
		if other and other != unit and are_enemies(unit, other) and not other.is_defeated():
			result.append(other)
	return result


static func is_engaged_at(unit: BaseUnit, at_cell: Vector2i, grid: BattleGrid) -> bool:
	return not get_adjacent_enemies(unit, at_cell, grid).is_empty()


## Recomputes BaseUnit.is_engaged for every unit on the grid and emits engagement_changed on change.
static func refresh_engagement(grid: BattleGrid) -> void:
	var bus := event_bus()
	for node in grid.get_all_occupants():
		var unit := node as BaseUnit
		if unit == null:
			continue
		var engaged := not unit.is_defeated() and is_engaged_at(unit, unit.cell, grid)
		if engaged != unit.is_engaged:
			unit.is_engaged = engaged
			unit.refresh_label()
			if bus:
				bus.engagement_changed.emit(unit.unit_id, engaged)


# --- Opportunity attacks ---

static func can_make_opportunity_attack(attacker: BaseUnit, statuses: StatusProcessor) -> bool:
	if attacker == null or attacker.is_defeated():
		return false
	if statuses and (statuses.has_flag(attacker, "disable_counter") or statuses.has_flag(attacker, "skip_turn")):
		return false
	return true


static func ignores_opportunity_attacks(mover: BaseUnit) -> bool:
	return bool(mover.buffs.get("ignore_opportunity_attack", {}).get("value", false))


## Enemies that get a free attack when `mover` steps from -> to.
## `already_attacked` (unit -> true) enforces one opportunity attack per enemy per move.
static func get_opportunity_attackers(mover: BaseUnit, from: Vector2i, to: Vector2i, grid: BattleGrid,
		statuses: StatusProcessor, already_attacked: Dictionary = {}) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	if ignores_opportunity_attacks(mover):
		return result
	var still_adjacent := get_adjacent_enemies(mover, to, grid)
	for enemy in get_adjacent_enemies(mover, from, grid):
		if enemy in still_adjacent or already_attacked.has(enemy):
			continue
		if can_make_opportunity_attack(enemy, statuses):
			result.append(enemy)
	return result


## How many opportunity attacks walking `path` would provoke (for UI previews). Ignores deaths.
static func preview_opportunity_attacks(mover: BaseUnit, path: Array[Vector2i], grid: BattleGrid,
		statuses: StatusProcessor) -> int:
	var done: Dictionary = {}
	for i in range(1, path.size()):
		for enemy in get_opportunity_attackers(mover, path[i - 1], path[i], grid, statuses, done):
			done[enemy] = true
	return done.size()


# --- Backstab ---

## True if a unit at attacker_cell is behind `target` relative to the target's facing.
static func is_backstab(attacker_cell: Vector2i, target: BaseUnit, grid: BattleGrid) -> bool:
	return is_backstab_from(grid.grid_to_world(attacker_cell), target)


static func is_backstab_from(attacker_world: Vector3, target: BaseUnit) -> bool:
	var to_attacker := attacker_world - target.global_position
	to_attacker.y = 0.0
	var facing := Vector3(target.facing_dir.x, 0.0, target.facing_dir.z)
	if to_attacker.length_squared() < 0.0001 or facing.length_squared() < 0.0001:
		return false
	var angle := rad_to_deg(facing.angle_to(to_attacker))
	return angle >= float(rule("backstab_min_angle_deg", 135.0)) - 0.01
