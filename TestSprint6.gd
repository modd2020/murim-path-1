extends SceneTree
## Sprint 6 verification: 3-tier money, shop, Information Guild intel, Chapter 1 quests 1-4,
## Save / Load of user://save_slot_1.json, battle -> quest wiring, and Web-export path hygiene
## (every res:// path exists with exact case, user:// paths are lowercase, no threads).
## Headless (exit code 0 = pass):  godot --headless --path . --script res://TestSprint6.gd

const BATTLE_SCENE := "res://scenes/battle/TestBattleSprint4.tscn"
const SAVE_PATH := "user://save_slot_1.json"

var _passed: int = 0
var _failed: int = 0
var _sig: Dictionary = {}  # signal name -> Array of argument arrays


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


func _record(bus: Node, names: Array[String]) -> void:
	for n in names:
		_sig[n] = []
		var sig_name := n
		bus.connect(n, func(a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null) -> void:
			var args := [a, b, c, d].filter(func(x: Variant) -> bool: return x != null)
			(_sig[sig_name] as Array).append(args))


## Whole-number floats -> int, recursively (JSON round trips turn ints into floats).
func _norm(v: Variant) -> Variant:
	if v is float and float(v) == floorf(float(v)):
		return int(v)
	if v is Dictionary:
		var out := {}
		for k: Variant in v:
			out[k] = _norm(v[k])
		return out
	if v is Array:
		var arr := []
		for x: Variant in v:
			arr.append(_norm(x))
		return arr
	return v


func _run() -> void:
	var bus := root.get_node("/root/EventBus")
	var dm := root.get_node("/root/DataManager")
	var party := root.get_node("/root/PartyManager")
	var econ := root.get_node("/root/EconomyManager")
	var qm := root.get_node("/root/QuestManager")
	var save := root.get_node("/root/SaveManager")
	_record(bus, ["money_changed", "item_bought", "item_sold", "intel_purchased", "quest_accepted",
		"quest_progress_updated", "quest_completed", "quest_turned_in", "faction_relation_changed",
		"enemy_defeated", "game_saved", "game_loaded", "save_failed", "time_of_day_changed"])
	party.reset_to_defaults()
	qm.reset()

	print("\n-- Data --")
	_check(dm.is_loaded, "DataManager loaded (incl. quests.json, economy.json)")
	var quests: Array[Dictionary] = dm.get_all_quests()
	_eq(quests.size(), 4, "4 Chapter 1 quests")
	_eq(quests.map(func(q: Dictionary) -> int: return int(q["order"])), [1, 2, 3, 4], "quests sorted by story order")
	_check("ชิงเหอ" in String(dm.get_chapter_data("ch1").get("name_th", "")), "Chapter 1: Qinghe border village")
	for q in quests:
		var rw: Dictionary = q.get("rewards", {})
		_check(rw.has("money") and rw.has("faction") and not (q.get("objectives", []) as Array).is_empty(),
			"%s has objectives, money and faction rewards" % q["id"])
	_check(not dm.get_faction_data("information_guild").is_empty(), "factions loaded")
	_eq(dm.get_intel_data("intel_black_wind_camp").get("category"), "quest", "intel catalogue loaded")

	print("\n-- 3-tier money --")
	_eq(econ.copper_per_silver(), 100, "1 ตำลึงเงิน = 100 อีแปะ (economy.json)")
	_eq(econ.copper_per_gold(), 1000, "1 ตำลึงทอง = 10 ตำลึงเงิน = 1000 อีแปะ")
	_eq(econ.to_copper({"gold": 1, "silver": 2, "copper": 35}), 1235, "1 gold 2 silver 35 copper = 1235")
	_eq(econ.from_copper(1235), {"gold": 1, "silver": 2, "copper": 35}, "1235 splits back exactly")
	var round_trip := true
	for n in range(0, 25000, 37):
		round_trip = round_trip and econ.to_copper(econ.from_copper(n)) == n
	_check(round_trip, "copper -> tiers -> copper round-trips for 0..25000")
	_eq(econ.to_copper({"silver": 2.0}), 200, "JSON float 2.0 silver accepted")
	for bad: Variant in [{"silver": -1}, {"silver": 1.5}, {"platinum": 1}, "100", -5, {"gold": 2000000000}]:
		_eq(econ.to_copper(bad), -1, "invalid amount %s rejected" % str(bad))
	_eq(econ.format_money(1235), "1 ตำลึงทอง 2 ตำลึงเงิน 35 อีแปะ", "format_money Thai")
	_eq(econ.format_money(200), "2 ตำลึงเงิน", "zero tiers skipped")
	_eq(econ.format_money(0), "0 อีแปะ", "empty purse")
	_eq(econ.get_balance(), 500, "starting balance 500 copper")
	_check(econ.add_money({"gold": 1}) and econ.get_balance() == 1500, "add 1 gold -> 1500")
	_check(econ.spend_money({"silver": 3, "copper": 1}) and econ.get_balance() == 1199, "spend 3 silver 1 copper -> 1199")
	_check(not econ.spend_money({"gold": 2}) and econ.get_balance() == 1199, "overspend refused, balance untouched")
	_check(not econ.add_money({"silver": -3}) and econ.get_balance() == 1199, "negative add refused")
	_eq((_sig["money_changed"] as Array).back(), [1199, -301], "money_changed(total, delta)")

	print("\n-- Shop --")
	var r: Dictionary = econ.buy_item("whetstone", 2)
	_check(r["ok"] and r["cost"] == 30 and party.get_item_count("whetstone") == 5 and econ.get_balance() == 1169, "buy 2 whetstones for 30", str(r))
	r = econ.buy_item("meridian_opening_elixir", 10)
	_check(not r["ok"] and econ.get_balance() == 1169 and party.get_item_count("meridian_opening_elixir") == 1, "can't afford 10 elixirs: nothing changes", str(r))
	r = econ.sell_item("whetstone", 1)
	_check(r["ok"] and r["income"] == 7 and econ.get_balance() == 1176, "sell whetstone at 50% (floor 7)", str(r))
	r = econ.sell_item("wild_ginseng_root", 1)
	_check(not r["ok"] and econ.get_balance() == 1176, "can't sell what the band doesn't have")
	_check(not econ.buy_item("no_such_item")["ok"] and not econ.buy_item("whetstone", 0)["ok"], "unknown item / zero quantity refused")
	_eq((_sig["item_bought"] as Array).back(), ["whetstone", 2, 30], "item_bought signal")
	_eq((_sig["item_sold"] as Array).back(), ["whetstone", 1, 7], "item_sold signal")

	print("\n-- Information Guild (หอข่าวสารหมื่นรู้) --")
	var guild_before: int = party.get_faction_relation("information_guild")
	r = econ.buy_intel("intel_black_wind_chief")
	var rep: Dictionary = r.get("intel", {})
	_check(r["ok"] and not r["already_known"] and econ.get_balance() == 976, "chief intel costs 2 silver", str(r))
	_check(String(rep.get("weakness", "")) != "" and String(rep.get("advice", "")) != "", "report has weakness + advice")
	var status_names: Array = (rep.get("statuses", []) as Array).map(func(s: Dictionary) -> String: return s["name_th"])
	_check("บอบช้ำภายใน" in status_names, "report lists statuses it is weak to (statuses.json names)", str(status_names))
	_check(String(rep.get("enemy_class", "")) != "" and not (rep.get("enemy_skills", []) as Array).is_empty(), "enemy class + skills from DataManager")
	_eq(party.get_faction_relation("information_guild"), guild_before + 2, "guild relation +2 per purchase")
	_eq((_sig["intel_purchased"] as Array).back(), ["intel_black_wind_chief"], "intel_purchased signal")
	r = econ.buy_intel("intel_black_wind_chief")
	_check(r["ok"] and r["already_known"] and econ.get_balance() == 976, "re-reading known intel is free")
	party.copper_cash = 10
	r = econ.buy_intel("intel_black_wind_camp")
	_check(not r["ok"] and not party.knows_intel("intel_black_wind_camp") and econ.get_balance() == 10, "too poor -> no intel, no charge")
	_check(not econ.buy_intel("intel_nonexistent")["ok"], "unknown intel refused")

	print("\n-- Battle -> quests --")
	var battle: Node3D = (load(BATTLE_SCENE) as PackedScene).instantiate()
	battle.enemy_ai_enabled = false
	battle.ai_step_delay = 0.0
	root.add_child(battle)
	await _frames(3)
	(battle.get_node("Units/Bandit") as BaseUnit).apply_hp_delta(-9999)
	await _frames(1)
	_eq((_sig["enemy_defeated"] as Array).back(), ["black_wind_bandit"], "a fallen bandit emits enemy_defeated(quest_tag)")
	battle.queue_free()
	await _frames(2)

	print("\n-- Quests 1-4 --")
	party.reset_to_defaults()
	qm.reset()
	const Q1 := "ch1_q1_bandits_at_the_gate"
	const Q2 := "ch1_q2_ginseng_for_old_wang"
	const Q3 := "ch1_q3_whispers_of_the_guild"
	const Q4 := "ch1_q4_black_wind_chief"
	_eq([qm.get_state(Q1), qm.get_state(Q2), qm.get_state(Q3), qm.get_state(Q4)], ["available", "available", "locked", "locked"], "initial quest states")
	_check(not qm.accept_quest(Q3)["ok"], "locked quest can't be accepted")
	_check(qm.accept_quest(Q1)["ok"] and qm.get_state(Q1) == "active", "Q1 accepted")
	_check(not qm.accept_quest(Q1)["ok"], "can't accept twice")
	_eq((_sig["quest_accepted"] as Array).back(), [Q1], "quest_accepted signal")
	bus.enemy_defeated.emit("black_wind_bandit")
	bus.enemy_defeated.emit("wolf")
	bus.enemy_defeated.emit("black_wind_bandit")
	_eq(qm.get_objective_progress(Q1, 0), [2, 3] as Array[int], "2/3 bandits (other enemies don't count)")
	_eq((_sig["quest_progress_updated"] as Array).back(), [Q1, 0, 2, 3], "quest_progress_updated signal")
	bus.enemy_defeated.emit("black_wind_bandit")
	bus.enemy_defeated.emit("black_wind_bandit")
	_check(qm.get_state(Q1) == "ready" and qm.get_objective_progress(Q1, 0) == ([3, 3] as Array[int]), "Q1 ready, progress capped at 3/3")
	_eq((_sig["quest_completed"] as Array).back(), [Q1], "quest_completed signal")
	var bal: int = econ.get_balance()
	var powder: int = party.get_item_count("golden_wound_powder")
	r = qm.turn_in_quest(Q1)
	_check(r["ok"] and qm.get_state(Q1) == "turned_in", "Q1 turned in", str(r))
	_eq(econ.get_balance() - bal, 150, "reward 1 silver 50 copper")
	_eq(party.get_item_count("golden_wound_powder") - powder, 2, "reward 2 golden wound powder")
	_eq([party.get_faction_relation("qinghe_village"), party.get_faction_relation("black_wind_bandits")], [10, -30], "faction relations +10 / -10")
	_eq((_sig["quest_turned_in"] as Array).back()[0], Q1, "quest_turned_in signal")
	_check(not qm.turn_in_quest(Q1)["ok"], "can't turn in twice")
	_eq(qm.get_state(Q3), "available", "Q1 unlocks Q3")

	_check(qm.accept_quest(Q2)["ok"], "Q2 accepted")
	party.add_item("wild_ginseng_root", 2)
	_eq(qm.get_objective_progress(Q2, 0), [2, 3] as Array[int], "collect objective follows the bag (2/3)")
	_check(not qm.turn_in_quest(Q2)["ok"], "can't turn in with 2/3")
	econ.buy_item("wild_ginseng_root", 1)
	_eq(qm.get_state(Q2), "ready", "3/3 roots -> ready")
	econ.sell_item("wild_ginseng_root", 1)
	_eq(qm.get_state(Q2), "active", "selling a root drops it back to active")
	econ.buy_item("wild_ginseng_root", 1)
	bal = econ.get_balance()
	r = qm.turn_in_quest(Q2)
	_check(r["ok"] and party.get_item_count("wild_ginseng_root") == 0, "turn-in hands over the 3 roots", str(r))
	_check(econ.get_balance() - bal == 200 and party.get_item_count("internal_healing_decoction") == 2, "reward 2 silver + decoction")

	_check(qm.accept_quest(Q3)["ok"], "Q3 accepted")
	r = econ.buy_intel("intel_black_wind_camp")
	_check(r["ok"] and qm.get_state(Q3) == "ready", "buying the camp intel completes Q3", str(r))
	_check(party.get_world_flag("black_wind_camp_located"), "intel reveals world flag")
	_check(qm.turn_in_quest(Q3)["ok"] and party.get_faction_relation("information_guild") == 12, "Q3 reward: guild +10 (+2 from the purchase)")

	_eq(qm.get_state(Q4), "available", "Q2 + Q3 unlock Q4")
	qm.accept_quest(Q4)
	_eq([qm.get_objective_progress(Q4, 0), qm.get_objective_progress(Q4, 1)], [[0, 1], [0, 1]], "Q4: Hero stage 0/1, chief 0/1")
	var camp := CampManager.new()
	root.add_child(camp)
	camp.debug_roll = 0.0
	var hero: UnitStats = party.get_member("hero")
	hero.current_qi = 30
	camp.attempt_meridian_breakthrough(hero, "", false)
	camp.queue_free()
	_eq(qm.get_objective_progress(Q4, 0), [1, 1] as Array[int], "Hero's breakthrough (Sprint 5 ritual) ticks the stage objective")
	bus.enemy_defeated.emit("black_wind_chief")
	_eq(qm.get_state(Q4), "ready", "chief defeated -> Q4 ready")
	bal = econ.get_balance()
	r = qm.turn_in_quest(Q4)
	_check(r["ok"] and econ.get_balance() - bal == 1500, "Q4 reward 1 gold 5 silver", str(r))
	_check(party.get_world_flag("ch1_complete") and party.get_faction_relation("black_wind_bandits") == -70, "chapter flag set, bandits -40")
	_eq(qm.get_quests_in_state("turned_in").size(), 4, "all 4 quests complete")

	print("\n-- Save / Load --")
	_eq(save.get_slot_path(1), SAVE_PATH, "slot 1 path is user://save_slot_1.json")
	save.delete_save(1)
	_check(not save.has_save(1), "no save yet")
	var snapshot_money: int = econ.get_balance()
	_check(not save.load_game(1) and save.last_error != "" and econ.get_balance() == snapshot_money, "loading a missing slot fails cleanly")
	_check(not (_sig["save_failed"] as Array).is_empty(), "save_failed signal")
	hero.equipment = {"weapon": "whetstone_blade", "armor": ""}
	hero.inherited_skill_id = "sword_1_vital_thrust"
	hero.lingering_injuries.assign(["fracture"])
	party.set_location("black_wind_valley", Vector3(12.5, 0, -3))
	party.sect_base_state = {"established": true, "name_th": "สำนักชิงเหอ", "level": 1, "facilities": {"kitchen": 1}}
	party.set_night(true)
	party.mark_rested(hero)
	var before: Dictionary = save.build_save_data()
	before.erase("saved_at_unix")
	_check(save.save_game(1), "save_game(1) ok", save.last_error)
	_check(FileAccess.file_exists(SAVE_PATH) and not FileAccess.file_exists(SAVE_PATH + ".tmp"), "file written, temp swapped away")
	_eq((_sig["game_saved"] as Array).back(), [1, SAVE_PATH], "game_saved signal")
	var on_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	for key: String in ["band_state", "sect_base_state", "roster", "inventory", "world_flags"]:
		_check(on_disk.has(key), "save has '%s'" % key)
	var band: Dictionary = on_disk["band_state"]
	for key: String in ["copper_cash", "rations", "band_morale", "is_night", "location_node", "location_position"]:
		_check(band.has(key), "band_state.%s saved" % key)
	var r0: Dictionary = on_disk["roster"][0]
	for key: String in ["class_id", "meridian_stage", "stats", "current_hp", "current_qi", "lingering_injuries", "inherited_skill_id", "equipment"]:
		_check(r0.has(key), "roster entry has %s" % key)

	party.reset_to_defaults()
	party.set_night(false)
	qm.reset()
	_check(party.get_member("hero").meridian_stage == 0 and qm.get_state(Q4) == "locked", "state wiped before loading")
	(_sig["time_of_day_changed"] as Array).clear()
	_check(save.load_game(1), "load_game(1) ok", save.last_error)
	var after: Dictionary = save.build_save_data()
	after.erase("saved_at_unix")
	_check(_norm(after) == _norm(before), "loaded state matches the saved state exactly",
		JSON.stringify(_norm(after)).left(300))
	var h2: UnitStats = party.get_member("hero")
	_check(h2.meridian_stage == 1 and h2.equipment.get("weapon") == "whetstone_blade" and h2.inherited_skill_id == "sword_1_vital_thrust"
		and h2.lingering_injuries == (["fracture"] as Array[String]), "roster: stage, equipment, inherited skill, injuries restored")
	_check(party.is_night and (_sig["time_of_day_changed"] as Array).back() == [true], "night restored (lighting notified)")
	_check(party.location_node == "black_wind_valley" and party.location_position.is_equal_approx(Vector3(12.5, 0, -3)), "map node + position restored")
	_check(bool(party.sect_base_state.get("established")) and party.has_rested(h2), "sect base + rest state restored")
	_check(qm.get_state(Q4) == "turned_in" and party.knows_intel("intel_black_wind_camp"), "quest log + known intel restored")
	_eq((_sig["game_loaded"] as Array).back(), [1], "game_loaded signal")

	var good := FileAccess.get_file_as_string(SAVE_PATH)
	var money_now: int = econ.get_balance()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	_check(not save.load_game(1) and econ.get_balance() == money_now, "corrupt file refused, state untouched", save.last_error)
	var future := on_disk.duplicate(true)
	future["version"] = 99
	f = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(future))
	f.close()
	_check(not save.load_game(1), "unknown save version refused")
	DirAccess.remove_absolute(SAVE_PATH)
	f = FileAccess.open(SAVE_PATH + ".tmp", FileAccess.WRITE)
	f.store_string(good)
	f.close()
	_check(save.load_game(1), "interrupted save: falls back to the .tmp file")
	save.delete_save(1)
	_check(not save.has_save(1), "delete_save removes the slot")

	print("\n-- Web export paths & settings --")
	var res_paths := {}
	var user_paths := {}
	var re := RegEx.create_from_string("(res|user)://[A-Za-z0-9_./-]*")
	for file in _project_files("res://"):
		var text := FileAccess.get_file_as_string(file)
		for m in re.search_all(text):
			var p := m.get_string()
			if p.begins_with("res://"):
				res_paths[p] = file
			else:
				user_paths[p] = file
	var bad_case: Array[String] = []
	for p: String in res_paths:
		if p == "res://" or p.ends_with("/") and _exists_exact(p.trim_suffix("/")):
			continue
		if not _exists_exact(p):
			bad_case.append("%s (in %s)" % [p, res_paths[p]])
	_check(res_paths.size() > 20, "found %d res:// paths in scripts / scenes / data" % res_paths.size())
	_check(bad_case.is_empty(), "every res:// path exists with exact (case-sensitive) spelling", str(bad_case))
	var bad_user: Array[String] = []
	for p: String in user_paths:
		if p != p.to_lower():
			bad_user.append(p)
	_check(bad_user.is_empty() and not user_paths.is_empty(), "user:// paths are lowercase", str(user_paths.keys()))
	_check(_exists_exact("res://scripts/autoload/SaveManager.gd") and not _exists_exact("res:" + "//Scripts/autoload/SaveManager.gd")
		and not _exists_exact("res:" + "//scripts/autoload/savemanager.gd"), "case check catches a wrong-case path")
	var cfg := ConfigFile.new()
	cfg.load("res://project.godot")
	_eq(cfg.get_value("rendering", "renderer/rendering_method", ""), "gl_compatibility", "Compatibility renderer")
	var threads: Array[String] = []
	for file in _project_files("res://scripts"):
		var src := FileAccess.get_file_as_string(file)
		for token: String in ["Thread.new", "WorkerThreadPool", "Mutex.new", "Semaphore.new"]:
			if token in src:
				threads.append("%s: %s" % [file, token])
	_check(threads.is_empty(), "no threads in game scripts (Web export without SharedArrayBuffer)", str(threads))
	for name: String in ["SaveManager", "EconomyManager", "QuestManager", "PartyManager"]:
		_check(root.has_node("/root/" + name), "%s autoload registered" % name)

	party.reset_to_defaults()
	qm.reset()
	print("\n==== Sprint 6: %d passed, %d failed ====" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


## .gd / .tscn / .tres / .json / project.godot files under dir (skips .godot / hidden folders).
func _project_files(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	var base := dir_path if dir_path.ends_with("/") else dir_path + "/"
	for f in dir.get_files():
		if f.get_extension() in ["gd", "tscn", "tres", "json", "godot", "cfg"]:
			out.append(base + f)
	for sub in dir.get_directories():
		if not sub.begins_with("."):
			out.append_array(_project_files(base + sub))
	return out


## True if every segment of a res:// path exists with exactly this spelling (Windows is
## case-insensitive, the Web build's virtual file system is not).
func _exists_exact(path: String) -> bool:
	var rel := path.trim_prefix("res://")
	if rel == "":
		return true
	var current := "res://"
	var parts := rel.split("/", false)
	for i in parts.size():
		var dir := DirAccess.open(current)
		if dir == null:
			return false
		var names: PackedStringArray = dir.get_files() if i == parts.size() - 1 else PackedStringArray()
		names.append_array(dir.get_directories())
		if not names.has(parts[i]):
			return false
		current = current.path_join(parts[i])
	return true
