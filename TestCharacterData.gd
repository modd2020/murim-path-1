extends SceneTree
## Character data verification: appearance / palettes / backgrounds / traits JSON and their cross-references.
## Run: godot --headless --path . --script res://TestCharacterData.gd   (exit code 0 = pass, 1 = fail)

const DataManagerScript := preload("res://scripts/autoload/DataManager.gd")
const STATS: Array[String] = ["STR", "AGI", "CON", "INT", "SPI"]

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	var dm: Node = DataManagerScript.new()
	_check(dm.load_all_data(), "load_all_data() returns true")

	_test_sprite_spec(dm)
	_test_body_sheets(dm)
	_test_presets(dm)
	_test_palettes(dm)
	_test_backgrounds(dm)
	_test_traits(dm)

	dm.free()
	print("\n==== Character data: %d passed, %d failed ====" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("  [PASS] ", label)
	else:
		_failed += 1
		printerr("  [FAIL] ", label, ("  -> " + detail) if detail != "" else "")


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, label, "expected %s, got %s" % [expected, actual])


func _ids(list: Variant) -> Array[String]:
	var out: Array[String] = []
	for entry: Variant in list:
		out.append(String((entry as Dictionary).get("id", "")))
	return out


func _test_sprite_spec(dm: Node) -> void:
	print("\n-- sprite_spec --")
	var spec: Dictionary = dm.get_sprite_spec()
	_eq(int(spec.get("frame_size_px", 0)), 288, "frame size 288 px")
	_eq(int(spec.get("unit_height_px", 0)), 207, "unit height 207 px")
	_eq((spec.get("drawn_directions", []) as Array).size(), 5, "5 drawn directions")
	_eq((spec.get("mirrored_directions", {}) as Dictionary).size(), 3, "3 mirrored directions")
	for anim: Variant in spec.get("animations", []):
		var frames := int((anim as Dictionary).get("frames", 0))
		_check(frames >= 2 and frames <= 6, "animation %s has 2-6 frames" % anim["id"], "got %d" % frames)
	_eq(dm.get_frames_per_direction(), 31, "31 frames per direction")
	_eq(dm.get_frames_per_direction() * 5, 155, "155 frames per body sheet")
	# Every weapon type used by a class has an attack group.
	var groups: Dictionary = spec.get("attack_group_by_weapon", {})
	for class_id: String in dm.get_all_class_ids():
		var weapon := String(dm.get_class_data(class_id).get("weapon_type", ""))
		_check(groups.has(weapon), "weapon '%s' (%s) has an attack group" % [weapon, class_id])


func _test_body_sheets(dm: Node) -> void:
	print("\n-- body_sheets --")
	var body_ids := _ids(dm.appearance.get("bodies", []))
	var groups: Dictionary = dm.get_sprite_spec().get("attack_group_by_weapon", {})
	for sheet: Dictionary in dm.body_sheets_by_id.values():
		var sid := String(sheet["id"])
		_check(not dm.get_class_data(String(sheet.get("class_id", ""))).is_empty(), "%s -> class exists" % sid)
		_check(body_ids.has(String(sheet.get("body", ""))), "%s -> body exists" % sid)
		_check(String(sheet.get("texture", "")).begins_with("res://assets/sprites/"), "%s texture under assets/sprites" % sid)
		if sheet.has("weapon_type_override"):
			_check(groups.has(String(sheet["weapon_type_override"])), "%s override weapon has attack group" % sid)
	# Chapter 1 needs Class 0 for both bodies and all nine Class 1 lines (male).
	for class_id: String in dm.get_all_class_ids():
		var tier := int(dm.get_class_data(class_id).get("tier", -1))
		if tier <= 1:
			_check(dm.body_sheets_by_id.has("%s_m" % class_id), "male sheet for %s" % class_id)


func _test_presets(dm: Node) -> void:
	print("\n-- presets --")
	var parts: Dictionary = dm.appearance.get("head_parts", {})
	var faces := _ids(parts.get("faces", []))
	var hairs := _ids(parts.get("hairs", []))
	var scars := _ids(parts.get("scars", []))
	var npc_heads := _ids(dm.appearance.get("npc_heads", []))
	_eq(faces.size(), 6, "6 faces")
	_eq(hairs.size(), 8, "8 hair styles")
	_eq(scars.size(), 4, "4 scars")
	for p: Dictionary in dm.presets_by_id.values():
		var pid := String(p["id"])
		var sheet: Variant = p.get("body_sheet")
		if sheet == null:
			_check(bool(p.get("portrait_only", false)), "%s without body sheet is portrait_only" % pid)
		else:
			_check(dm.body_sheets_by_id.has(String(sheet)), "%s -> body sheet '%s' exists" % [pid, sheet])
		_check(not dm.get_palette_entry("factions", String(p.get("palette", ""))).is_empty(), "%s -> palette exists" % pid)
		_check(float(p.get("scale", 0.0)) >= 1.0 and float(p.get("scale", 0.0)) <= 1.25, "%s scale within 1.0-1.25" % pid)
		if p.has("npc_head"):
			_check(npc_heads.has(String(p["npc_head"])), "%s -> npc head exists" % pid)
		else:
			_check(faces.has(String(p.get("face", ""))), "%s -> face exists" % pid)
			_check(hairs.has(String(p.get("hair", ""))), "%s -> hair exists" % pid)
			_check(not dm.get_palette_entry("hair_colors", String(p.get("hair_color", ""))).is_empty(), "%s -> hair color exists" % pid)
			_check(not dm.get_palette_entry("skin_tones", String(p.get("skin", ""))).is_empty(), "%s -> skin tone exists" % pid)
			var scar: Variant = p.get("scar")
			_check(scar == null or scars.has(String(scar)), "%s -> scar valid" % pid)
	_check(bool(dm.get_preset_data("mu_chen").get("player_customizable", false)), "mu_chen is player customizable")


func _test_palettes(dm: Node) -> void:
	print("\n-- palettes --")
	_eq((dm.palettes.get("skin_tones", []) as Array).size(), 4, "4 skin tones")
	_eq((dm.palettes.get("hair_colors", []) as Array).size(), 5, "5 hair colors")
	_eq((dm.palettes.get("factions", []) as Array).size(), 4, "4 faction palettes")
	for key: String in ["skin_tones", "hair_colors", "factions"]:
		for entry: Variant in dm.palettes.get(key, []):
			var e := entry as Dictionary
			var colors: Array = e.get("colors", [e.get("color", "")])
			for c: Variant in colors:
				_check(Color.html_is_valid(String(c)), "%s.%s color %s is valid" % [key, e.get("id"), c])
	for ring: String in ["ally", "enemy", "neutral"]:
		_check(Color.html_is_valid(String((dm.palettes.get("team_rings", {}) as Dictionary).get(ring, ""))), "team ring %s valid" % ring)


func _test_backgrounds(dm: Node) -> void:
	print("\n-- backgrounds --")
	_eq(dm.get_backgrounds_of_type("upbringing").size(), 4, "4 protagonist upbringings")
	_check(dm.get_backgrounds_of_type("recruit").size() >= 4, "at least 4 recruit backgrounds")
	for bg: Dictionary in dm.backgrounds_by_id.values():
		var total := 0
		for stat: String in (bg.get("stat_bonus", {}) as Dictionary).keys():
			_check(STATS.has(stat), "%s stat key %s is valid" % [bg["id"], stat])
			total += int(bg["stat_bonus"][stat])
		_eq(total, 2, "%s gives +2 stat points total" % bg["id"])
		_check(not (bg.get("effects", {}) as Dictionary).is_empty(), "%s has effects" % bg["id"])


func _test_traits(dm: Node) -> void:
	print("\n-- traits --")
	_eq(int(dm.trait_rules.get("positive_picks", 0)), 1, "1 positive trait pick")
	_eq(int(dm.trait_rules.get("max_negative_picks", 0)), 1, "up to 1 negative trait")
	_check(dm.get_traits_of_polarity("positive").size() >= 3, "at least 3 positive traits")
	_check(dm.get_traits_of_polarity("negative").size() >= 3, "at least 3 negative traits")
	for t: Dictionary in dm.traits_by_id.values():
		_check(["positive", "negative"].has(String(t.get("polarity", ""))), "%s polarity valid" % t["id"])
		_check(not (t.get("effects", {}) as Dictionary).is_empty(), "%s has effects" % t["id"])
