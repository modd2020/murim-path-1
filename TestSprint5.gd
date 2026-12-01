extends SceneTree
## Sprint 5 verification: band state (PartyManager), UnitStats camp fields, CampManager activities
## (cook / repair / treat / rest / meditate / meridian ritual / wait), CampScene + CampUI wiring and
## night effects in the battle scene. Headless (exit code 0 = pass):
##   godot --headless --path . --script res://TestSprint5.gd

const CAMP_SCENE := "res://scenes/camp/CampScene.tscn"
const BATTLE_SCENE := "res://scenes/battle/TestBattleSprint4.tscn"

var _passed: int = 0
var _failed: int = 0
var _activities: Array = []  # [activity_type, message]
var _times: Array[bool] = []
var _results: Array = []  # [unit_id, success, new_stage]
var _completed: Array = []  # [unit_id, new_stage, unlocked]
var _band_updates: int = 0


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


func _run() -> void:
	var bus := root.get_node("/root/EventBus")
	var dm := root.get_node("/root/DataManager")
	var party := root.get_node("/root/PartyManager")
	bus.camp_activity_completed.connect(func(a: String, m: String) -> void: _activities.append([a, m]))
	bus.time_of_day_changed.connect(func(n: bool) -> void: _times.append(n))
	bus.meridian_breakthrough_result.connect(func(u: String, s: bool, st: int) -> void: _results.append([u, s, st]))
	bus.meridian_breakthrough_completed.connect(func(u: String, st: int, ids: Array[String]) -> void: _completed.append([u, st, ids]))
	bus.band_resources_updated.connect(func() -> void: _band_updates += 1)

	print("\n-- Data --")
	_check(dm.is_loaded, "DataManager loaded (incl. camp_rules.json)")
	_eq(dm.get_items_by_type("meal").size(), 6, "6 meals in items.json")
	var meal_names: Array[String] = []
	for m in dm.get_items_by_type("meal"):
		meal_names.append(String(m["name_th"]))
	_check("ซุปกระดูกหมูตุ๋นโสมป่า" in meal_names and "สุราหมักข้าวฟ่างและไก่ขอทาน" in meal_names, "GDD meal names present")
	_check(dm.get_items_by_type("medicine").size() >= 1, "herbal medicine for lingering injuries")
	_check(not dm.get_item_data("whetstone").is_empty() and not dm.get_item_data("blacksmith_toolkit").is_empty(), "repair materials (whetstone, toolkit)")
	_eq(dm.get_items_by_type("breakthrough_herb").size(), 1, "meridian breakthrough elixir")
	for it in dm.items_by_id.values():
		_check(it.has("price_copper"), "item %s has a copper price" % it["id"])
	for sig: String in ["time_of_day_changed", "band_resources_updated", "camp_activity_completed", "meridian_breakthrough_result"]:
		_check(bus.has_signal(sig), "EventBus.%s declared" % sig)

	print("\n-- PartyManager (band state) --")
	party.reset_to_defaults()
	_eq(party.copper_cash, 500, "copper_cash from starting_band")
	_eq(party.rations, 6, "rations")
	_eq(party.band_morale, 50, "band_morale")
	_eq(party.is_night, false, "starts by day")
	_eq(party.get_item_count("whetstone"), 3, "inventory loaded")
	_eq(party.roster.size(), 3, "roster of 3")
	var hero: UnitStats = party.get_member("hero")
	var sw: UnitStats = party.get_member("swordsman")
	var hero_cd: Dictionary = dm.get_class_data("novice_0")
	_eq(hero.get_max_hp(hero_cd), 110, "Hero Max HP 110")
	_eq(hero.get_max_qi(hero_cd), 30, "Novice Max Qi capped at 30 (stage 0)")
	_eq([hero.current_hp, hero.current_qi], [66, 15], "Hero starts at 60% HP / 50% Qi")
	_eq(hero.lingering_injuries, ["internal_injury"] as Array[String], "Hero carries internal_injury")
	_eq(sw.weapon_durability, 45, "Swordsman weapon durability 45")
	party.change_morale(500)
	_eq(party.band_morale, 100, "morale clamps at 100")
	party.change_morale(-500)
	_eq(party.band_morale, 0, "morale clamps at 0")
	_check(not party.remove_item("whetstone", 9) and party.get_item_count("whetstone") == 3, "can't remove more items than owned")
	party.reset_to_defaults()
	hero = party.get_member("hero")
	sw = party.get_member("swordsman")

	print("\n-- UnitStats meridian stage --")
	var u := UnitStats.new()
	u.inner_qi = 8
	u.current_qi = 30
	_eq(u.get_max_qi(hero_cd), 30, "fresh novice capped at 30")
	var adv := u.advance_meridian_stage(hero_cd, 3)
	_check(adv["ok"] and u.meridian_stage == 1 and int(adv["new_max_qi"]) == 104, "stage 1 lifts the cap: Max Qi 30 -> 104", str(adv))
	_eq(u.current_qi, 30, "current Qi kept on breakthrough")
	u.meridian_stage = 3
	_check(not u.advance_meridian_stage(hero_cd, 3)["ok"] and u.meridian_stage == 3, "stage capped at 3")
	_eq(u.weapon_durability, 100, "weapon_durability defaults to 100")

	var camp := CampManager.new()
	root.add_child(camp)
	await _frames(1)

	print("\n-- Cooking --")
	var r := camp.cook_meal("mantou_dried_meat")
	_check(r["ok"] and party.rations == 5 and party.band_satiety == 80 and party.band_morale == 52, "mantou: -1 ration, satiety +30, morale +2", str(r))
	_check(party.camp_buffs.is_empty(), "basic meal gives no camp buff")
	_check(not _activities.is_empty() and _activities.back()[0] == "cook", "camp_activity_completed('cook', ...) emitted")
	r = camp.cook_meal("salted_wild_boar")
	_check(r["ok"] and party.get_item_count("salted_wild_boar") == 0 and party.rations == 4, "boar uses its ingredients + 1 ration")
	_check(party.band_satiety == 100 and party.band_morale == 60, "satiety caps at 100, morale +8")
	_check(party.camp_buffs.size() == 1 and party.camp_buffs[0]["id"] == "boar_vigor", "camp_buff boar_vigor (STR +1) set")
	r = camp.cook_meal("salted_wild_boar")
	_check(not r["ok"] and party.rations == 4 and "วัตถุดิบ" in String(r["message"]), "no ingredients left -> refused, nothing spent", str(r))
	var hp_h := hero.current_hp
	var hp_s := sw.current_hp
	r = camp.cook_meal("ginseng_bone_soup")
	_eq(hero.current_hp - hp_h, 8, "ginseng soup heals 15% (halved by Hero's internal injury)")
	_eq(sw.current_hp - hp_s, 17, "ginseng soup heals Swordsman 15% of 110")
	_check(party.camp_buffs.size() == 1 and party.camp_buffs[0]["id"] == "ginseng_warmth", "new meal buff replaces the old one (1 slot)")
	party.rations = 0
	r = camp.cook_meal("mantou_dried_meat")
	_check(not r["ok"] and "เสบียงไม่พอ" in String(r["message"]), "no rations -> can't cook", str(r))
	r = camp.cook_meal("whetstone")
	_check(not r["ok"], "non-meal item can't be cooked")
	party.rations = 4

	print("\n-- Maintenance --")
	_eq(roundi(camp.get_extra_material_chance(sw)), 20, "Swordsman (AGI 9) wastes less material: 20%")
	_eq(roundi(camp.get_extra_material_chance(hero)), 35, "Hero (AGI 6): 35%")
	camp.debug_roll = 50.0
	r = camp.repair_equipment(sw, "whetstone")
	_check(r["ok"] and sw.weapon_durability == 70 and party.get_item_count("whetstone") == 2, "whetstone +25 (45 -> 70), 1 used", str(r))
	camp.debug_roll = 0.0
	r = camp.repair_equipment(sw, "whetstone")
	_check(r["ok"] and sw.weapon_durability == 95 and party.get_item_count("whetstone") == 0 and r["extra_used"], "botched roll eats an extra whetstone", str(r))
	hero.weapon_durability = 20
	r = camp.repair_equipment(hero, "blacksmith_toolkit")
	_check(r["ok"] and hero.weapon_durability == 50 and party.get_item_count("blacksmith_toolkit") == 0, "no spare material -> toolkit repairs only half (+30)", str(r))
	camp.debug_roll = -1.0
	r = camp.repair_equipment(hero, "whetstone")
	_check(not r["ok"], "no whetstones left -> refused")
	var archer: UnitStats = party.get_member("archer")
	party.add_item("whetstone", 1)
	r = camp.repair_equipment(archer, "whetstone")
	archer.weapon_durability = 100
	r = camp.repair_equipment(archer, "whetstone")
	_check(not r["ok"] and party.get_item_count("whetstone") >= 0, "full durability -> nothing to repair")

	print("\n-- Treatment, rest, meditation --")
	r = camp.treat_injury(hero, "bone_setting_poultice")
	_check(not r["ok"] and party.get_item_count("bone_setting_poultice") == 1, "wrong medicine -> refused, nothing used", str(r))
	r = camp.treat_injury(hero, "internal_healing_decoction")
	_check(r["ok"] and hero.lingering_injuries.is_empty() and party.get_item_count("internal_healing_decoction") == 0, "decoction cures internal_injury", str(r))
	r = camp.treat_injury(sw, "bone_setting_poultice")
	_check(r["ok"] and not sw.has_injury("fracture"), "poultice cures Swordsman's fracture")
	hero.current_hp = 40
	hero.current_qi = 0
	r = camp.rest_unit(hero)
	_check(r["ok"] and hero.current_hp == 73 and hero.current_qi == 15, "rest: HP +30% (33), Qi +50% (15)", str(r))
	r = camp.rest_unit(hero)
	_check(not r["ok"], "rest only once per day / night")
	r = camp.meditate(hero)
	_check(not r["ok"], "meditation shares the once-per-period limit")
	sw.current_qi = 0
	r = camp.meditate(sw)
	_check(r["ok"] and sw.current_qi == 78, "meditation: Qi +100%", str(r))

	print("\n-- Wait until night --")
	var rations_before: int = party.rations
	_times.clear()
	r = camp.wait_until_night()
	_check(r["ok"] and party.is_night and party.rations == rations_before - 1, "wait: day -> night, -1 ration")
	_eq(_times, [true] as Array[bool], "time_of_day_changed(true) emitted")
	_check(camp.rest_unit(hero)["ok"], "rest allowed again in the new period")
	party.rations = 0
	var morale: int = party.band_morale
	r = camp.wait_until_night()
	_check(not party.is_night and party.band_morale == maxi(0, morale - 10), "no rations: night -> dawn, band goes hungry (morale -10)", str(r))
	_eq(_times, [true, false] as Array[bool], "time_of_day_changed(false) at dawn")
	party.rations = 5

	print("\n-- Meridian Breakthrough --")
	party.reset_to_defaults()
	hero = party.get_member("hero")
	sw = party.get_member("swordsman")
	var odds := camp.get_breakthrough_chance(hero, "", false)
	_check(is_equal_approx(odds["chance"], 33.0), "stage 0: base 60 + stat 3 - internal injury 30 = 33%", str(odds))
	hero.lingering_injuries.clear()
	odds = camp.get_breakthrough_chance(hero, "", false)
	_check(is_equal_approx(odds["chance"], 63.0), "without the injury: 63%", str(odds))
	odds = camp.get_breakthrough_chance(hero, "meridian_opening_elixir", true)
	_check(is_equal_approx(odds["herb"], 20.0) and is_equal_approx(odds["supporter"], 15.0) and is_equal_approx(odds["chance"], 95.0),
		"elixir +20, Qi supporter +15, capped at 95%", str(odds))
	hero.current_qi = 5
	r = camp.attempt_meridian_breakthrough(hero, "meridian_opening_elixir", true)
	_check(not r["ok"] and party.get_item_count("meridian_opening_elixir") == 1 and hero.meridian_stage == 0, "too little Qi -> refused, elixir kept", str(r))
	hero.current_qi = 30
	_results.clear()
	_completed.clear()
	camp.debug_rolls.assign([10.0])
	r = camp.attempt_meridian_breakthrough(hero, "meridian_opening_elixir", true)
	_check(r["ok"] and r["success"] and hero.meridian_stage == 1, "breakthrough succeeds -> stage 1", str(r))
	_eq(hero.get_max_qi(hero_cd), 104, "Novice Max Qi cap lifted: 104")
	_eq(party.get_item_count("meridian_opening_elixir"), 0, "elixir consumed")
	_eq(_results, [["hero", true, 1]], "meridian_breakthrough_result(hero, true, 1)")
	_check(_completed.size() == 1 and (_completed[0][2] as Array).size() == 9, "meridian_breakthrough_completed lists 9 unlocked tier-1 classes")
	sw.current_qi = 78
	camp.debug_rolls.assign([99.0, 99.0])
	r = camp.attempt_meridian_breakthrough(sw, "", false)
	_check(r["ok"] and not r["success"] and sw.meridian_stage == 1, "failed ritual keeps the stage", str(r))
	_check(r["status_id"] == "qi_dispersed" and sw.current_qi == 58 and sw.pending_statuses.has("qi_dispersed"), "failure -> qi_dispersed: Qi -20 (statuses.json)", str(r))
	_eq(_results.back(), ["swordsman", false, 1], "meridian_breakthrough_result(swordsman, false, 1)")
	camp.debug_rolls.assign([99.0, 10.0])
	r = camp.attempt_meridian_breakthrough(sw, "", false)
	_check(r["status_id"] == "berserk" and sw.pending_statuses.has("berserk"), "backlash roll -> berserk (ธาตุไฟเข้าแทรก)", str(r))
	_check(camp.meditate(sw)["ok"] and not sw.pending_statuses.has("qi_dispersed"), "meditation clears qi_dispersed")
	r = camp.cook_meal("oolong_tea_pastry")
	_check(r["ok"] and not sw.pending_statuses.has("berserk"), "oolong tea calms berserk")
	_check(is_equal_approx(camp.get_breakthrough_chance(sw, "", false)["buff"], 5.0), "calm_mind buff adds +5% to the ritual")
	camp.wait_until_night()
	_check(is_equal_approx(camp.get_breakthrough_chance(sw, "", false)["night"], 5.0), "night bonus +5%")
	sw.meridian_stage = 3
	r = camp.attempt_meridian_breakthrough(sw, "", false)
	_check(not r["ok"] and sw.meridian_stage == 3, "stage 3 is the last stage")
	camp.debug_rolls.clear()
	camp.queue_free()

	print("\n-- CampScene & CampUI --")
	party.reset_to_defaults()
	var scene: Node3D = (load(CAMP_SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(5)
	var ui: CampUI = scene.ui
	var cm: CampManager = scene.camp
	cm.debug_roll = 50.0
	_check(ui != null and ui.camp == cm, "CampUI bound to the scene's CampManager")
	_eq(ui.root.mouse_filter, Control.MOUSE_FILTER_IGNORE, "full-screen UI root ignores the mouse")
	for n in ["TopBar", "RosterPanel", "ActivityPanel", "ModeBar"]:
		_eq(ui.root.get_node(n).mouse_filter, Control.MOUSE_FILTER_STOP, "%s catches the mouse" % n)
	var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var rects: Array[Rect2] = []
	for n in ["TopBar", "RosterPanel", "ActivityPanel", "ModeBar"]:
		rects.append((ui.root.get_node(n) as Control).get_global_rect())
	var inside := true
	var overlap := false
	for i in rects.size():
		inside = inside and vp.encloses(rects[i])
		for j in range(i + 1, rects.size()):
			overlap = overlap or rects[i].intersects(rects[j])
	_check(inside and not overlap, "camp panels fit the %dx%d screen without overlapping" % [vp.size.x, vp.size.y], str(rects))
	_eq(ui.mode_buttons.keys(), ["cook", "maintain", "treat", "meridian"], "4 mode tabs")
	_check("ทำอาหาร" in ui.mode_buttons["cook"].text and "ทะลวงชีพจร" in ui.mode_buttons["meridian"].text, "tab labels in Thai + English")
	_check("ยามวิกาล" in ui.wait_button.text, "wait button: 'รอจนถึงยามวิกาล'")
	_check("5 ตำลึงเงิน" in ui.copper_label.text and "6" in ui.rations_label.text and "กลางวัน" in ui.time_label.text, "top bar shows copper / rations / day")
	_eq(ui.member_buttons.size(), 3, "roster cards")
	_eq(scene.member_sprites.size(), 3, "band sprites seated around the fire")
	_check(scene.get_node("Props/FireLight") != null and scene.get_node("Props/Lantern") != null, "camp fire light + meditation lantern")

	ui.action_buttons["cook:mantou_dried_meat"].pressed.emit()
	await _frames(2)
	_check(party.rations == 5 and ui.is_toast_visible() and "หมั่นโถว" in ui.toast_label.text, "Cook button -> CampManager -> toast", ui.toast_label.text)
	_check("5" in ui.rations_label.text, "top bar refreshes after band_resources_updated")
	_check(not ui.action_buttons.has("cook:salted_wild_boar") or not ui.action_buttons["cook:salted_wild_boar"].disabled, "boar can be cooked (ingredients owned)")
	ui.action_buttons["cook:salted_wild_boar"].pressed.emit()
	await _frames(2)
	_check(ui.action_buttons["cook:salted_wild_boar"].disabled, "boar button disables once ingredients run out")
	_check("พละกำลัง" in ui.buff_label.text, "camp buff shown in the top bar")

	ui.member_buttons["swordsman"].pressed.emit()
	await _frames(2)
	_eq(ui.selected_unit_id, "swordsman", "roster card selects the member")
	ui.mode_buttons["maintain"].pressed.emit()
	await _frames(2)
	_eq(ui.current_mode, "maintain", "Maintain tab")
	ui.action_buttons["repair:whetstone"].pressed.emit()
	await _frames(2)
	_eq(party.get_member("swordsman").weapon_durability, 70, "Repair button repairs the selected member's weapon")

	ui.select_member("hero")
	ui.set_mode("treat")
	await _frames(2)
	_check(ui.action_buttons["treat:bone_setting_poultice"].disabled and not ui.action_buttons["treat:internal_healing_decoction"].disabled,
		"only medicines that match Hero's injury are enabled")
	ui.action_buttons["treat:internal_healing_decoction"].pressed.emit()
	await _frames(2)
	_check(party.get_member("hero").lingering_injuries.is_empty(), "Treat button cures internal_injury")
	ui.action_buttons["meditate"].pressed.emit()
	await _frames(2)
	_eq(party.get_member("hero").current_qi, 30, "Meditate button restores Hero's Qi to full")
	_check(ui.action_buttons["rest"].disabled, "Rest locked after meditating this period")

	ui.set_mode("meridian")
	await _frames(2)
	_check(ui.herb_check != null and not ui.herb_check.disabled and not ui.supporter_check.disabled, "elixir + supporter options available")
	_check("63%" in ui.chance_label.text, "chance preview 63%", ui.chance_label.text)
	ui.herb_check.button_pressed = true
	await _frames(2)
	ui.supporter_check.button_pressed = true
	await _frames(2)
	_check("95%" in ui.chance_label.text, "preview updates with elixir + supporter: 95%", ui.chance_label.text)
	cm.debug_roll = 10.0
	ui.action_buttons["meridian"].pressed.emit()
	await _frames(2)
	_check(party.get_member("hero").meridian_stage == 1 and "สำเร็จ" in ui.toast_label.text, "ritual button -> stage 1 + success toast", ui.toast_label.text)
	_check(ui.last_result.get("success", false), "UI kept the result for the toast colour")

	var sun: DirectionalLight3D = scene.get_node("Sun")
	var dn: DayNightLighting = scene.day_night
	ui.wait_button.pressed.emit()
	await create_timer(dn.transition_time + 0.3).timeout
	_check(party.is_night and "รุ่งสาง" in ui.wait_button.text and "ยามวิกาล" in ui.time_label.text, "Wait button -> night; label flips to 'wait for dawn'")
	_check(is_equal_approx(sun.light_energy, dn.night_sun_energy), "camp sun dims to moonlight", str(sun.light_energy))
	var lantern: OmniLight3D = scene.get_node("Props/Lantern")
	_check(lantern.light_energy > 1.0, "meditation lantern lit at night")
	ui.wait_button.pressed.emit()
	await create_timer(dn.transition_time + 0.3).timeout
	_check(not party.is_night and is_equal_approx(sun.light_energy, dn.day_sun_energy) and is_equal_approx(lantern.light_energy, 0.0), "dawn: sun back, lantern off")

	var src := FileAccess.get_file_as_string("res://scripts/ui/CampUI.gd")
	var writes: Array[String] = []
	for w in ["current_hp =", "current_qi =", "weapon_durability =", "meridian_stage =", "lingering_injuries.erase",
			"pending_statuses.erase", "clamp_vitals", "heal_hp(", "change_qi(", "advance_meridian", "add_item(",
			"remove_item(", "add_rations(", "change_morale(", "change_satiety(", "set_night(", "add_camp_buff(", "mark_rested("]:
		if w in src:
			writes.append(w)
	_check(writes.is_empty(), "CampUI.gd never writes UnitStats / band state (CampManager + EventBus only)", str(writes))
	scene.queue_free()
	await _frames(2)

	print("\n-- Night in battle --")
	party.reset_to_defaults()
	party.set_night(true)
	var battle: Node3D = (load(BATTLE_SCENE) as PackedScene).instantiate()
	battle.enemy_ai_enabled = false
	battle.ai_step_delay = 0.0
	root.add_child(battle)
	await _frames(5)
	var ex: SkillExecutor = battle.executor
	var archer_u: BaseUnit = battle.get_node("Units/Archer")
	var bow: Dictionary = ex.get_skill("bow_1_cloud_arrow")
	_check(ex.is_night, "battle reads PartyManager.is_night")
	_eq(ex.get_skill_range(archer_u, bow).y, 4, "night: Cloud Arrow reach 6 -> 4 (combat_rules night.ranged_range_penalty)")
	_check(is_equal_approx(ex.get_backstab_mult(), 1.75), "night ambush: backstab x1.5 -> x1.75")
	var bsun: DirectionalLight3D = battle.get_node("Sun")
	var bdn: DayNightLighting = battle.get_node("DayNight")
	_check(is_equal_approx(bsun.light_energy, bdn.night_sun_energy), "battle scene uses the night lighting")
	var hero_u: BaseUnit = battle.get_node("Units/Hero")
	var bandit_u: BaseUnit = battle.get_node("Units/Bandit")
	var night_dmg: int = ex.calculate_damage(hero_u, bandit_u, 1.0, "STR", {"backstab": true})["damage"]
	party.set_night(false)
	await _frames(1)
	_check(not ex.is_night and ex.get_skill_range(archer_u, bow).y == 6, "day again: full range")
	var day_dmg: int = ex.calculate_damage(hero_u, bandit_u, 1.0, "STR", {"backstab": true})["damage"]
	_check(night_dmg > day_dmg, "night backstab hits harder (%d > %d)" % [night_dmg, day_dmg])
	battle.queue_free()
	await _frames(2)
	party.reset_to_defaults()

	print("\n==== Sprint 5: %d passed, %d failed ====" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
