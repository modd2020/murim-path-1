class_name SkillExecutor
extends Node
## Resolves unit actions: moves (with opportunity attacks), basic attacks and skills.
## Validates and deducts Personal Qi, rolls hit, computes damage (combat_rules.json formula),
## applies backstab / parry / armor pierce / break guard, and hands statuses to StatusProcessor.
##
## Damage = max(min_damage, round((base_attack_power + stat * stat_damage_scale) * dmg_mult
##          * weakened(physical only) * backstab - defender CON * con_mitigation * (1 - armor_pierce)))
##          then halved-by-parry style reduction if the defender has a parry buff and isn't fractured.

## Skill keys whose behaviour lands in later sprints — logged so testers know they were skipped.
const DEFERRED_EFFECT_KEYS: Array[String] = ["command_free_basic_attack", "pull_tiles",
	"overwatch_stop_movement", "move_reduction", "ignore_ally_blocking"]

@export var rng_seed: int = 0  ## 0 = random seed.
@export var attack_impact_delay: float = 0.25  ## Seconds between attack animation and damage (0 = instant).

var grid: BattleGrid
var status_processor: StatusProcessor
var rng := RandomNumberGenerator.new()
## Night battle (PartyManager.is_night, set by the battle controller): combat_rules.json "night".
var is_night: bool = false
## -1 = roll normally, 0 = always miss, 1 = always hit (tests / debugging).
var debug_force_hit: int = -1


func _ready() -> void:
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	var bus := CombatRules.event_bus()
	if bus:
		bus.unit_died.connect(_on_unit_died)


func setup(battle_grid: BattleGrid, statuses: StatusProcessor) -> void:
	grid = battle_grid
	status_processor = statuses


# --- Skill data & targeting ---

func get_skill(skill_id: String) -> Dictionary:
	var dm := CombatRules.data_manager()
	return dm.get_skill_data(skill_id) if dm else {}


func is_ranged(skill: Dictionary) -> bool:
	return int(skill.get("range", 0)) >= int(CombatRules.rule("ranged_skill_min_range", 2))


## (min, max) range for the caster, after blinded's range_penalty on ranged skills and, at night,
## the night ranged_range_penalty (shorter sight lines).
func get_skill_range(caster: BaseUnit, skill: Dictionary) -> Vector2i:
	var max_r := int(skill.get("range", 0))
	var min_r := int(skill.get("min_range", 1 if max_r > 0 else 0))
	if is_ranged(skill):
		max_r -= roundi(status_processor.get_sum(caster, "range_penalty"))
		if is_night:
			max_r -= int(get_night_rule("ranged_range_penalty", 0))
	return Vector2i(min_r, maxi(min_r, max_r))


func get_night_rule(key: String, default_value: Variant = null) -> Variant:
	return (CombatRules.rule("night", {}) as Dictionary).get(key, default_value)


## Backstab damage multiplier; night ambushes add night.backstab_dmg_mult_bonus.
func get_backstab_mult() -> float:
	var mult := float(CombatRules.rule("backstab_dmg_mult", 1.5))
	if is_night:
		mult += float(get_night_rule("backstab_dmg_mult_bonus", 0.0))
	return mult


func get_basic_attack_range() -> Vector2i:
	var cfg: Dictionary = CombatRules.rule("basic_attack", {})
	return Vector2i(1, int(cfg.get("range", 1)))


## Cells the caster may click to use the skill.
func get_target_cells(caster: BaseUnit, skill: Dictionary) -> Array[Vector2i]:
	if String(skill.get("aoe_shape", "single")) == "self":
		return [caster.cell]
	var r := get_skill_range(caster, skill)
	return grid.get_cells_in_range(caster.cell, r.x, r.y)


## Cells hit when the skill is aimed at target_cell.
func get_affected_cells(caster: BaseUnit, skill: Dictionary, target_cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	match String(skill.get("aoe_shape", "single")):
		"self":
			cells.append(caster.cell)
		"line_2":
			var d := target_cell - caster.cell
			var step := Vector2i(signi(d.x), signi(d.y))
			if step.x != 0 and step.y != 0:
				step.y = 0  # 4-directional lines only
			for i in range(1, int(skill.get("range", 2)) + 1):
				cells.append(caster.cell + step * i)
		"square_2x2":
			for o: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				cells.append(target_cell + o)
		"cone_front":
			var d2 := target_cell - caster.cell
			var side := Vector2i(d2.y, d2.x).sign()
			cells.append_array([target_cell, target_cell + side, target_cell - side])
		_:
			cells.append(target_cell)
	var in_bounds: Array[Vector2i] = []
	for c in cells:
		if grid.is_in_bounds(c):
			in_bounds.append(c)
	return in_bounds


## Returns "" if the caster can use skill_id on target_cell right now, else a human-readable reason.
func validate_skill(caster: BaseUnit, skill_id: String, target_cell: Vector2i) -> String:
	var skill := get_skill(skill_id)
	if skill.is_empty():
		return "unknown skill '%s'" % skill_id
	if String(skill.get("class_id", "")) != caster.class_id:
		return "%s doesn't know %s" % [caster.display_name, skill_id]
	if caster.is_defeated():
		return "%s is defeated" % caster.display_name
	if status_processor.has_flag(caster, "disable_skills"):
		return "%s cannot use skills (sealed meridians)" % caster.display_name
	var cost := int(skill.get("qi_cost", 0))
	if caster.current_qi < cost:
		return "not enough Qi (%d/%d)" % [caster.current_qi, cost]
	if not target_cell in get_target_cells(caster, skill):
		return "target out of range"
	var shape := String(skill.get("aoe_shape", "single"))
	var occupant := grid.get_occupant(target_cell) as BaseUnit
	if shape == "single" and (occupant == null or not CombatRules.are_enemies(caster, occupant) or occupant.is_defeated()):
		return "needs an enemy target"
	if shape == "ally_single" and (occupant == null or CombatRules.are_enemies(caster, occupant) or occupant.is_defeated()):
		return "needs an ally target"
	return ""


# --- Hit & damage ---

func get_hit_chance(attacker: BaseUnit, defender: BaseUnit) -> float:
	var chance := float(CombatRules.rule("base_hit_chance", 90.0))
	chance *= status_processor.get_multiplier(attacker, "accuracy_mult")
	chance *= 1.0 - float(defender.buffs.get("dodge_bonus", {}).get("value", 0.0))
	return clampf(chance, float(CombatRules.rule("min_hit_chance", 5.0)), float(CombatRules.rule("max_hit_chance", 100.0)))


func roll_hit(chance: float) -> bool:
	if debug_force_hit >= 0:
		return debug_force_hit == 1
	return rng.randf() * 100.0 < chance


func is_physical(scaling_stat: String) -> bool:
	return scaling_stat in (CombatRules.rule("physical_stats", ["STR", "AGI"]) as Array)


## Pure damage calculation (no RNG, no side effects).
## opts: backstab (bool), armor_pierce (float 0..1), break_guard (bool).
func calculate_damage(attacker: BaseUnit, defender: BaseUnit, dmg_mult: float, scaling_stat: String,
		opts: Dictionary = {}) -> Dictionary:
	var result := {"damage": 0, "backstab": bool(opts.get("backstab", false)), "parried": false, "weakened": false}
	if dmg_mult <= 0.0:
		return result
	var stat := attacker.stats.get_stat_value(scaling_stat, attacker.class_data)
	var raw := (float(CombatRules.rule("base_attack_power", 10.0)) + stat * float(CombatRules.rule("stat_damage_scale", 3.0))) * dmg_mult
	var physical := is_physical(scaling_stat)
	if physical:
		var weak := status_processor.get_multiplier(attacker, "physical_dmg_mult")
		result["weakened"] = weak < 1.0
		raw *= weak
	if result["backstab"]:
		raw *= get_backstab_mult()
	var con := defender.stats.get_stat_value("CON", defender.class_data)
	var dmg := raw - con * float(CombatRules.rule("con_mitigation", 1.0)) * (1.0 - clampf(float(opts.get("armor_pierce", 0.0)), 0.0, 1.0))
	if physical and defender.buffs.has("parry_dmg_reduction") and not bool(opts.get("break_guard", false)) \
			and not status_processor.has_flag(defender, "disable_parry"):
		dmg *= 1.0 - float(defender.buffs["parry_dmg_reduction"]["value"])
		result["parried"] = true
	result["damage"] = maxi(int(CombatRules.rule("min_damage", 1)), roundi(dmg))
	return result


## Plays the attack, rolls hit, applies damage. Awaitable. Returns
## {hit, damage, backstab, parried, weakened, hit_chance}.
func resolve_attack(attacker: BaseUnit, defender: BaseUnit, dmg_mult: float, scaling_stat: String,
		opts: Dictionary = {}, label: String = "attacks") -> Dictionary:
	var backstab := CombatRules.is_backstab(attacker.cell, defender, grid)
	var calc_opts := opts.duplicate()
	calc_opts["backstab"] = backstab
	var result := calculate_damage(attacker, defender, dmg_mult, scaling_stat, calc_opts)
	var chance := get_hit_chance(attacker, defender)
	result["hit_chance"] = chance
	result["hit"] = roll_hit(chance)

	attacker.play_attack_toward(defender.cell, grid)
	if attack_impact_delay > 0.0:
		await get_tree().create_timer(attack_impact_delay).timeout

	var tags: Array[String] = []
	if backstab:
		tags.append("%sBACKSTAB x%s" % ["NIGHT " if is_night else "", get_backstab_mult()])
	if result["weakened"]:
		tags.append("weakened")
	if result["parried"]:
		tags.append("parried")
	var tag_text := (" [" + ", ".join(tags) + "]") if not tags.is_empty() else ""
	if result["hit"]:
		defender.apply_hp_delta(-int(result["damage"]))
		CombatRules.log_event("%s %s %s: %d damage (hit %.0f%%)%s -> HP %d/%d" % [attacker.display_name, label,
			defender.display_name, result["damage"], chance, tag_text, defender.current_hp, defender.max_hp])
	else:
		CombatRules.log_event("%s %s %s: MISS (hit %.0f%%)" % [attacker.display_name, label, defender.display_name, chance])
	var bus := CombatRules.event_bus()
	if bus:
		bus.attack_resolved.emit(attacker.unit_id, defender.unit_id, result)
	return result


# --- Actions ---

## Walks `path` (starting at unit.cell) one cell at a time, resolving opportunity attacks before
## each step. Stops early if the unit is defeated. Awaitable.
## Returns {tiles, opportunity_attacks, interrupted}.
func execute_move(unit: BaseUnit, path: Array[Vector2i]) -> Dictionary:
	var result := {"tiles": 0, "opportunity_attacks": 0, "interrupted": false}
	if path.size() < 2 or path[0] != unit.cell:
		return result
	var attacked: Dictionary = {}
	var oa_cfg: Dictionary = CombatRules.rule("opportunity_attack", {})
	for i in range(1, path.size()):
		var from := path[i - 1]
		var to := path[i]
		for enemy in CombatRules.get_opportunity_attackers(unit, from, to, grid, status_processor, attacked):
			attacked[enemy] = true
			var bus := CombatRules.event_bus()
			if bus:
				bus.opportunity_attack_triggered.emit(enemy.unit_id, unit.unit_id)
			CombatRules.log_event("%s disengages from %s -> Opportunity Attack!" % [unit.display_name, enemy.display_name])
			await resolve_attack(enemy, unit, float(oa_cfg.get("dmg_mult", 0.8)),
				String(oa_cfg.get("scaling_stat", "STR")), {}, "opportunity-attacks")
			if unit.is_defeated():
				break
		if unit.is_defeated():
			result["interrupted"] = true
			break
		var step: Array[Vector2i] = [from, to]
		await unit.move_along_path(step, grid)
		result["tiles"] = int(result["tiles"]) + 1
	result["opportunity_attacks"] = attacked.size()
	if int(result["tiles"]) > 0:
		CombatRules.log_event("%s moves %d tile(s) to %s" % [unit.display_name, result["tiles"], unit.cell])
		status_processor.on_unit_moved(unit, int(result["tiles"]))
	CombatRules.refresh_engagement(grid)
	return result


## Basic (no Qi) attack on an adjacent enemy. Awaitable. Returns {ok, error?, ...attack result}.
func execute_basic_attack(attacker: BaseUnit, target_cell: Vector2i) -> Dictionary:
	var target := grid.get_occupant(target_cell) as BaseUnit
	var r := get_basic_attack_range()
	var dist := grid.get_distance(attacker.cell, target_cell)
	if target == null or not CombatRules.are_enemies(attacker, target) or target.is_defeated():
		return {"ok": false, "error": "needs an enemy target"}
	if dist < r.x or dist > r.y:
		return {"ok": false, "error": "target out of range"}
	var cfg: Dictionary = CombatRules.rule("basic_attack", {})
	var res := await resolve_attack(attacker, target, float(cfg.get("dmg_mult", 1.0)), String(cfg.get("scaling_stat", "STR")))
	res["ok"] = true
	return res


## Validates, deducts Personal Qi, then applies damage / statuses / buffs / Qi restore. Awaitable.
## Returns {ok, error?, qi_spent, targets: Array[{unit_id, hit, damage, backstab, status_applied}]}.
func execute_skill(caster: BaseUnit, skill_id: String, target_cell: Vector2i) -> Dictionary:
	var err := validate_skill(caster, skill_id, target_cell)
	if err != "":
		CombatRules.log_event("%s can't use %s: %s" % [caster.display_name, skill_id, err])
		return {"ok": false, "error": err}
	var skill := get_skill(skill_id)
	var cost := int(skill.get("qi_cost", 0))
	caster.try_spend_qi(cost)
	CombatRules.log_event("%s uses %s (%s) — Qi -%d -> %d/%d" % [caster.display_name, skill.get("name_th", skill_id),
		skill_id, cost, caster.current_qi, caster.max_qi])
	if target_cell != caster.cell:
		caster.face_cell(target_cell, grid)

	var shape := String(skill.get("aoe_shape", "single"))
	var targets: Array[BaseUnit] = []
	for c in get_affected_cells(caster, skill, target_cell):
		var u := grid.get_occupant(c) as BaseUnit
		if u == null or u.is_defeated() or targets.has(u):
			continue
		var wants_ally := shape in ["ally_single", "self"]
		if wants_ally != CombatRules.are_enemies(caster, u):
			targets.append(u)

	var bus := CombatRules.event_bus()
	if bus:
		var ids: Array[String] = []
		for t in targets:
			ids.append(t.unit_id)
		bus.skill_executed.emit(caster.unit_id, skill_id, ids)

	var out := {"ok": true, "qi_spent": cost, "targets": []}
	var dmg_mult := float(skill.get("dmg_mult", 0.0))
	for t in targets:
		var entry := {"unit_id": t.unit_id, "hit": true, "damage": 0, "backstab": CombatRules.is_backstab(caster.cell, t, grid),
			"status_applied": false}
		if dmg_mult > 0.0 and t != caster:
			var r := await resolve_attack(caster, t, dmg_mult, String(skill.get("scaling_stat", "STR")),
				{"armor_pierce": float(skill.get("armor_pierce", 0.0)), "break_guard": bool(skill.get("break_guard", false))},
				"hits")
			entry["hit"] = r["hit"]
			entry["damage"] = r["damage"] if r["hit"] else 0
			entry["backstab"] = r["backstab"]
		if entry["hit"] and bool(skill.get("break_guard", false)) and t.buffs.has("parry_dmg_reduction"):
			t.buffs.erase("parry_dmg_reduction")
			t.refresh_label()
			CombatRules.log_event("%s's guard is broken" % t.display_name)
		if entry["hit"] and skill.has("status_id") and not t.is_defeated():
			var guaranteed := bool(skill.get("backstab_guaranteed_status", false)) and bool(entry["backstab"])
			entry["status_applied"] = status_processor.try_inflict(caster, t, skill, guaranteed)
		if skill.has("restore_qi"):
			var gained := t.restore_qi(int(skill["restore_qi"]))
			CombatRules.log_event("%s restores %d Qi to %s" % [caster.display_name, gained, t.display_name])
		(out["targets"] as Array).append(entry)

	if skill.has("buff_effect"):
		var turns := int(CombatRules.rule("buff_duration_turns", 1))
		for key: String in (skill["buff_effect"] as Dictionary):
			caster.buffs[key] = {"value": skill["buff_effect"][key], "turns": turns, "skill_id": skill_id}
		caster.refresh_label()
		CombatRules.log_event("%s gains %s until their next turn" % [caster.display_name, ", ".join((skill["buff_effect"] as Dictionary).keys())])
	if dmg_mult <= 0.0 and targets.is_empty() and not skill.has("buff_effect"):
		CombatRules.log_event("%s hits nothing" % skill_id)
	for key in DEFERRED_EFFECT_KEYS:
		if skill.has(key):
			CombatRules.log_event("(effect '%s' of %s arrives in a later sprint)" % [key, skill_id])
	CombatRules.refresh_engagement(grid)
	return out


## Defend / parry stance (HUD "R"): applies combat_rules.defend_stance.buff_effect to the unit
## until its next turn. Returns {ok, error?}.
func execute_defend(unit: BaseUnit) -> Dictionary:
	if unit.is_defeated():
		return {"ok": false, "error": "defeated"}
	var cfg: Dictionary = CombatRules.rule("defend_stance", {})
	var effects: Dictionary = cfg.get("buff_effect", {})
	if effects.is_empty():
		return {"ok": false, "error": "defend_stance not configured"}
	var cost := int(cfg.get("qi_cost", 0))
	if cost > 0 and not unit.try_spend_qi(cost):
		return {"ok": false, "error": "not enough Qi"}
	var turns := int(CombatRules.rule("buff_duration_turns", 1))
	for key: String in effects:
		unit.buffs[key] = {"value": effects[key], "turns": turns, "skill_id": "defend_stance"}
	unit.refresh_label()
	unit.play_state(BaseUnit.AnimState.IDLE)
	CombatRules.log_event("%s takes a defensive stance (%s)" % [unit.display_name, ", ".join(effects.keys())])
	return {"ok": true}


## Uses a consumable from items.json on `user`: heal_hp, restore_qi, cure_statuses.
## Inventory counts are owned by the caller. Returns {ok, error?, healed, qi, cured}.
func execute_item(user: BaseUnit, item_id: String) -> Dictionary:
	var dm := CombatRules.data_manager()
	var item: Dictionary = dm.get_item_data(item_id) if dm else {}
	if item.is_empty():
		return {"ok": false, "error": "unknown item '%s'" % item_id}
	if user.is_defeated():
		return {"ok": false, "error": "defeated"}
	var result := {"ok": true, "healed": 0, "qi": 0, "cured": [] as Array[String]}
	if item.has("heal_hp"):
		var before := user.current_hp
		user.apply_hp_delta(int(item["heal_hp"]))
		result["healed"] = user.current_hp - before
	if item.has("restore_qi"):
		result["qi"] = user.restore_qi(int(item["restore_qi"]))
	for sid: String in item.get("cure_statuses", []):
		if user.has_status(sid):
			status_processor.remove_status(user, sid)
			(result["cured"] as Array[String]).append(sid)
	CombatRules.log_event("%s uses %s — HP +%d, Qi +%d%s" % [user.display_name, item.get("name_th", item_id),
		result["healed"], result["qi"], (", cured " + ", ".join(result["cured"])) if not (result["cured"] as Array).is_empty() else ""])
	return result


func _on_unit_died(unit_id: String) -> void:
	if grid == null:
		return
	for node in grid.get_all_occupants():
		var u := node as BaseUnit
		if u and u.unit_id == unit_id:
			grid.set_occupant(u.cell, null)
			CombatRules.log_event("%s is defeated!" % u.display_name)
	CombatRules.refresh_engagement(grid)
