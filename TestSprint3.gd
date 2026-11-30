extends SceneTree
## Sprint 3 verification: drives TestBattleSprint3.tscn through turn order, engagement,
## opportunity attacks, backstab, Qi costs, Phase 1 statuses, skips and battle end.
## Run: godot --headless --path . --script res://TestSprint3.gd   (exit code 0 = pass, 1 = fail)

const SCENE := "res://scenes/battle/TestBattleSprint3.tscn"

var _passed: int = 0
var _failed: int = 0
var _log: Array[String] = []
var _skipped: Array[String] = []
var _removed: Array[String] = []
var _winner: int = -1


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("  [PASS] ", label)
	else:
		_failed += 1
		printerr("  [FAIL] ", label, ("  -> " + detail) if detail != "" else "")


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, label, "expected %s, got %s" % [expected, actual])


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _log_has(fragment: String, since: int = 0) -> bool:
	for i in range(since, _log.size()):
		if fragment in _log[i]:
			return true
	return false


func _reset(units: Array[BaseUnit], sp: StatusProcessor) -> void:
	for u in units:
		sp.clear_all(u)
		u.buffs.clear()
		u.current_hp = u.max_hp
		u.current_qi = u.max_qi
		u.refresh_label()


func _run() -> void:
	var scene: Node3D = (load(SCENE) as PackedScene).instantiate()
	scene.enemy_ai_enabled = false
	scene.ai_step_delay = 0.0
	scene.get_node("SkillExecutor").attack_impact_delay = 0.0
	root.add_child(scene)
	var bus := root.get_node("/root/EventBus")
	bus.combat_log.connect(func(m: String) -> void: _log.append(m))
	bus.turn_skipped.connect(func(id: String, _r: String) -> void: _skipped.append(id))
	bus.status_removed.connect(func(id: String, sid: String) -> void: _removed.append("%s:%s" % [id, sid]))
	bus.battle_ended.connect(func(w: int) -> void: _winner = w)
	await _frames(5)

	var grid: BattleGrid = scene.grid
	var tm: TurnManager = scene.turn_manager
	var ex: SkillExecutor = scene.executor
	var sp: StatusProcessor = scene.status_processor
	var hero: BaseUnit = scene.get_node("Units/Hero")
	var sw: BaseUnit = scene.get_node("Units/Swordsman")
	var bandit: BaseUnit = scene.get_node("Units/Bandit")
	var archer: BaseUnit = scene.get_node("Units/Archer")
	var all: Array[BaseUnit] = [hero, sw, bandit, archer]
	var dm := root.get_node("/root/DataManager")

	print("\n-- Data --")
	_eq(int(dm.get_class_data("sword_1")["move_range"]), 5, "move_range from classes.json (sword_1 = 5)")
	_eq(sw.get_move_range(), 5, "BaseUnit.get_move_range reads class data")
	_check(not dm.get_combat_rules().is_empty(), "combat_rules.json loaded")

	print("\n-- Turn order --")
	var order := tm.build_turn_order()
	var ids: Array[String] = []
	for u in order:
		ids.append(u.unit_id)
	_eq(ids, ["swordsman", "archer", "hero", "bandit"] as Array[String], "alternating order sorted by Initiative")
	_eq([sw.get_initiative(), archer.get_initiative(), hero.get_initiative(), bandit.get_initiative()], [11, 10, 8, 6], "initiatives")
	_eq(tm.round_number, 1, "round 1 started")
	_check(tm.active_unit == sw and tm.is_player_turn(), "swordsman acts first")
	_eq(tm.get_move_points(sw), 5, "move points reset to move range")
	_check(tm.can_act(sw), "action available at turn start")

	print("\n-- Engagement & Opportunity Attack --")
	ex.debug_force_hit = 1
	sw.place_on_grid(grid, Vector2i(7, 9))
	sw.facing_dir = Vector3(0, 0, -1)
	var path_in := grid.find_path(sw.cell, Vector2i(7, 7))
	var mark := _log.size()
	var r_in := await ex.execute_move(sw, path_in)
	_eq(int(r_in["opportunity_attacks"]), 0, "approaching an enemy provokes no opportunity attack")
	_check(sw.is_engaged and bandit.is_engaged, "adjacent units become ENGAGED")
	_check(not hero.is_engaged, "distant unit not engaged")

	sw.facing_dir = Vector3(0, 0, -1)
	var expected_oa: int = ex.calculate_damage(bandit, sw, 0.8, "STR",
		{"backstab": CombatRules.is_backstab(bandit.cell, sw, grid)})["damage"]
	var hp0 := sw.current_hp
	mark = _log.size()
	var r_out := await ex.execute_move(sw, grid.find_path(sw.cell, Vector2i(7, 9)))
	_eq(int(r_out["opportunity_attacks"]), 1, "disengaging triggers one opportunity attack")
	_eq(hp0 - sw.current_hp, expected_oa, "opportunity attack damage = 0.8x basic (combat_rules)")
	_check(_log_has("Opportunity Attack", mark), "OA written to combat log")
	_check(not sw.is_engaged and not bandit.is_engaged, "engagement cleared after leaving")

	sw.place_on_grid(grid, Vector2i(7, 7))
	CombatRules.refresh_engagement(grid)
	var qi0 := sw.current_qi
	var ws := await ex.execute_skill(sw, "sword_1_wave_step", sw.cell)
	_check(ws["ok"] and sw.current_qi == qi0 - 20, "Wave Step costs 20 Personal Qi", "qi %d -> %d" % [qi0, sw.current_qi])
	_check(sw.buffs.has("ignore_opportunity_attack"), "Wave Step grants ignore_opportunity_attack")
	var r_ws := await ex.execute_move(sw, grid.find_path(sw.cell, Vector2i(7, 9)))
	_eq(int(r_ws["opportunity_attacks"]), 0, "buff lets the unit disengage freely")
	sw.buffs.clear()

	sw.place_on_grid(grid, Vector2i(7, 7))
	sp.apply_status(bandit, "fracture")
	var r_fr := await ex.execute_move(sw, grid.find_path(sw.cell, Vector2i(7, 9)))
	_eq(int(r_fr["opportunity_attacks"]), 0, "fractured enemy (disable_counter) can't opportunity-attack")
	sp.remove_status(bandit, "fracture")
	_reset(all, sp)

	print("\n-- Backstab --")
	bandit.facing_dir = Vector3(0, 0, 1)  # facing south (+Z)
	_check(CombatRules.is_backstab(Vector2i(7, 5), bandit, grid), "attacker directly behind -> backstab")
	_check(CombatRules.is_backstab(Vector2i(6, 5), bandit, grid), "attacker diagonally behind -> backstab")
	_check(not CombatRules.is_backstab(Vector2i(7, 7), bandit, grid), "attacker in front -> no backstab")
	_check(not CombatRules.is_backstab(Vector2i(6, 6), bandit, grid), "attacker at the side -> no backstab")
	var normal: int = ex.calculate_damage(sw, bandit, 1.15, "AGI")["damage"]
	var stab: int = ex.calculate_damage(sw, bandit, 1.15, "AGI", {"backstab": true})["damage"]
	_check(stab > normal, "backstab damage > normal", "%d vs %d" % [stab, normal])
	_eq(stab, roundi((10.0 + 9 * 3.0) * 1.15 * 1.5 - 8.0), "backstab formula (base + AGI*3) * 1.15 * 1.5 - CON")

	sp.debug_force_roll = 0  # every status roll fails...
	sw.place_on_grid(grid, Vector2i(7, 5))
	var vt := await ex.execute_skill(sw, "sword_1_vital_thrust", bandit.cell)
	_check(vt["ok"] and vt["targets"][0]["backstab"], "Vital Thrust from behind is a backstab")
	_eq(vt["targets"][0]["damage"], stab, "backstab Vital Thrust deals backstab damage")
	_check(bandit.has_status("bleed"), "...but backstab_guaranteed_status still applies bleed")
	sp.clear_all(bandit)
	bandit.facing_dir = Vector3(0, 0, 1)
	sw.place_on_grid(grid, Vector2i(7, 7))
	var vt2 := await ex.execute_skill(sw, "sword_1_vital_thrust", bandit.cell)
	_check(vt2["ok"] and not vt2["targets"][0]["backstab"] and not bandit.has_status("bleed"),
		"from the front the bleed roll can fail")
	sp.debug_force_roll = -1
	_reset(all, sp)

	print("\n-- Personal Qi --")
	hero.place_on_grid(grid, Vector2i(7, 7))
	_eq(hero.max_qi, 30, "novice Qi capped at 30")
	var ds := await ex.execute_skill(hero, "novice_desperate_strike", bandit.cell)
	_check(ds["ok"] and hero.current_qi == 20, "Desperate Strike deducts 10 Qi", "qi=%d" % hero.current_qi)
	hero.current_qi = 5
	var hp_b := bandit.current_hp
	var ds2 := await ex.execute_skill(hero, "novice_desperate_strike", bandit.cell)
	_check(not ds2["ok"] and "Qi" in String(ds2["error"]), "insufficient Qi is rejected", str(ds2))
	_check(hero.current_qi == 5 and bandit.current_hp == hp_b, "rejected skill spends no Qi and deals no damage")
	_check(ex.validate_skill(hero, "sword_1_vital_thrust", bandit.cell) != "", "can't use another class's skill")
	_check(ex.validate_skill(sw, "sword_1_vital_thrust", archer.cell) != "", "out-of-range target rejected")
	_eq(sp.get_inflict_chance(hero, bandit, dm.get_skill_data("novice_desperate_strike")), 24.0,
		"status chance = 30 + (STR 5 - STR 8) * 2 (CLAUDE.md formula)")
	_reset(all, sp)
	hero.place_on_grid(grid, Vector2i(5, 12))
	sw.place_on_grid(grid, Vector2i(9, 12))

	print("\n-- Phase 1 statuses --")
	sp.apply_status(bandit, "bleed")
	_eq(int(bandit.statuses["bleed"]["turns"]), 3, "bleed duration 3 from statuses.json")
	var hpb := bandit.current_hp
	sp.process_turn_end(bandit)
	_eq(hpb - bandit.current_hp, roundi(0.08 * bandit.max_hp), "bleed ticks 8% max HP at turn end")
	_eq(int(bandit.statuses["bleed"]["turns"]), 2, "duration counts down")
	hpb = bandit.current_hp
	_eq(sp.on_unit_moved(bandit, 3), 5, "bleed move_penalty_dmg (5) per move action")
	_eq(hpb - bandit.current_hp, 5, "move penalty applied to HP")
	sp.process_turn_end(bandit)
	sp.process_turn_end(bandit)
	_check(not bandit.has_status("bleed") and "bandit:bleed" in _removed, "bleed removed when duration ends")

	var base_hit: int = ex.calculate_damage(bandit, hero, 1.0, "STR")["damage"]
	sp.apply_status(bandit, "weakened")
	var weak_hit: int = ex.calculate_damage(bandit, hero, 1.0, "STR")["damage"]
	_eq(base_hit, roundi((10.0 + 8 * 3.0) - 5.0), "basic attack damage (10 + STR 8*3) - CON 5")
	_eq(weak_hit, roundi((10.0 + 8 * 3.0) * 0.7 - 5.0), "weakened: physical damage x0.7")
	_eq(ex.calculate_damage(bandit, hero, 1.0, "INT")["damage"], roundi((10.0 + 3 * 3.0) - 5.0),
		"weakened doesn't reduce non-physical (INT) damage")
	sp.clear_all(bandit)

	var arrow: Dictionary = dm.get_skill_data("bow_1_cloud_arrow")
	_eq(ex.get_skill_range(archer, arrow), Vector2i(2, 6), "Cloud Arrow range 2-6")
	_eq(ex.get_hit_chance(archer, hero), 90.0, "base hit chance 90%")
	sp.apply_status(archer, "blinded")
	_eq(ex.get_skill_range(archer, arrow), Vector2i(2, 4), "blinded: ranged skill range -2")
	_eq(ex.get_hit_chance(archer, hero), 45.0, "blinded: accuracy x0.5")
	_eq(ex.get_basic_attack_range(), Vector2i(1, 1), "melee basic attack range unaffected")
	sp.clear_all(archer)

	var raw_unbuffed: int = ex.calculate_damage(sw, bandit, 1.0, "AGI")["damage"]
	bandit.buffs["parry_dmg_reduction"] = {"value": 0.5, "turns": 1, "skill_id": "sabre_1_earth_stance"}
	var parried := ex.calculate_damage(sw, bandit, 1.0, "AGI")
	_check(parried["parried"] and int(parried["damage"]) == roundi((10.0 + 9 * 3.0 - 8.0) * 0.5),
		"Earth Stance parry halves physical damage", "%s vs unbuffed %d" % [parried["damage"], raw_unbuffed])
	sp.apply_status(bandit, "fracture")
	var fr := ex.calculate_damage(sw, bandit, 1.0, "AGI")
	_check(not fr["parried"] and int(fr["damage"]) == raw_unbuffed, "fracture: disable_parry ignores the parry buff")
	sp.clear_all(bandit)
	_check(not ex.calculate_damage(sw, bandit, 1.0, "AGI", {"break_guard": true})["parried"], "break_guard bypasses parry")
	bandit.buffs.clear()
	_reset(all, sp)

	print("\n-- Turn flow --")
	_check(tm.active_unit == sw, "still the swordsman's turn")
	var used: bool = await scene.request_skill("sword_1_wave_step", sw.cell)
	_check(used and not tm.can_act(sw), "skill consumes the turn's action")
	_check(not await scene.request_skill("sword_1_wave_step", sw.cell), "second action in the same turn rejected")
	sp.apply_status(archer, "paralysis")  # generic skip_turn flag
	scene.end_turn()
	await _frames(5)
	_check("archer" in _skipped, "unit with a skip_turn status is skipped and announced")
	_check(not archer.has_status("paralysis"), "skip-turn status still counts down at turn end")
	_check(tm.active_unit == hero, "turn passes to hero after the skip", str(tm.active_unit))
	_check(not await scene.request_move(Vector2i(5, 7)), "move beyond MP rejected")
	_check(await scene.request_move(Vector2i(5, 10)), "move within MP accepted")
	_eq(tm.get_move_points(hero), 2, "move points spent (4 - 2)")
	_check(await scene.request_move(Vector2i(6, 9)), "remaining MP can be used in a second move")
	_eq(tm.get_move_points(hero), 0, "all MP spent")
	scene.end_turn()
	await _frames(10)
	_eq(tm.round_number, 2, "after the last unit acts, round 2 begins")
	_check(tm.active_unit == sw and sw.buffs.is_empty(), "Wave Step buff expires at the caster's next turn")

	hero.apply_hp_delta(-9999)
	await _frames(2)
	_check(hero.is_defeated() and grid.get_occupant(hero.cell) == null, "defeated unit frees its cell")
	_check(not tm.build_turn_order().has(hero), "defeated unit dropped from turn order")

	scene.enemy_ai_enabled = true
	mark = _log.size()
	scene.end_turn()
	for i in 600:
		await process_frame
		if tm.active_unit == sw:
			break
	_check(_log_has("Bandit Archer", mark) and (_log_has("uses", mark) or _log_has("moves", mark)), "enemy AI acts on its turn")
	_check(tm.active_unit == sw and tm.round_number == 3, "AI turns end and control returns to the player",
		"active=%s round=%d" % [tm.active_unit, tm.round_number])

	bandit.apply_hp_delta(-9999)
	archer.apply_hp_delta(-9999)
	_check(tm.check_battle_over() and _winner == TurnManager.PLAYER_TEAM, "battle ends with player victory")

	print("\n==== Sprint 3: %d passed, %d failed ====" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
