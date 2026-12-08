extends SceneTree
## SaveManager verification: save/load round trip, version check, import validation.
## Run: godot --headless --path . --script res://TestSaveManager.gd   (exit code 0 = pass, 1 = fail)

const SaveManagerScript := preload("res://scripts/autoload/SaveManager.gd")

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	var sm: Node = SaveManagerScript.new()
	var backup := ""
	if FileAccess.file_exists(SaveManagerScript.SAVE_PATH):
		backup = FileAccess.get_file_as_string(SaveManagerScript.SAVE_PATH)

	var state := {"band_state": {"copper_cash": 120, "rations": 8}, "roster": [{"uid": "mu_chen", "meridian_stage": 0}]}
	_check(sm.save_game(state), "save_game() returns true")
	_check(not sm.has_unsaved_progress, "save clears unsaved flag")
	var loaded: Dictionary = sm.load_game()
	_eq(int(loaded.get("save_version", -1)), SaveManagerScript.SAVE_VERSION, "save_version written")
	_eq(int(loaded["band_state"]["copper_cash"]), 120, "round trip keeps copper_cash")
	_eq(String(loaded["roster"][0]["uid"]), "mu_chen", "round trip keeps roster")

	sm.mark_unsaved()
	_check(sm.has_unsaved_progress, "mark_unsaved() sets flag")

	_check(sm.parse_save_text("not json").is_empty(), "garbage text rejected")
	_check(sm.parse_save_text("[1,2]").is_empty(), "non-object JSON rejected")
	_check(sm.parse_save_text("{\"band_state\":{}}").is_empty(), "missing save_version rejected")
	_check(sm.parse_save_text("{\"save_version\":999}").is_empty(), "future save_version rejected")
	_check(not sm.import_save_from_text("oops"), "import of bad file fails")
	_eq(int(sm.load_game()["band_state"]["copper_cash"]), 120, "failed import keeps old save")
	_check(sm.import_save_from_text("{\"save_version\":1,\"band_state\":{\"copper_cash\":5}}"), "import of valid file succeeds")
	_eq(int(sm.load_game()["band_state"]["copper_cash"]), 5, "import replaces save")

	if backup != "":
		sm.import_save_from_text(backup)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveManagerScript.SAVE_PATH))
	sm.free()
	print("\n==== SaveManager: %d passed, %d failed ====" % [_passed, _failed])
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
