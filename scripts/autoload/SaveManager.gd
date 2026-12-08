extends Node
## Dynamic save DB: user://save_slot_1.json (IndexedDB on the Web export).
## Browsers can wipe IndexedDB (Safari after ~7 days unused, private mode, cleared site data),
## so players can also export the save to a file and import it back.
## Web-only helpers (persist request, leave-page warning, file picker) live in
## export_presets.cfg -> html/head_include.

const SAVE_PATH := "user://save_slot_1.json"
const SAVE_VERSION := 1
const EXPORT_FILE_NAME := "murim_path_save.json"

var has_unsaved_progress: bool = false
var _import_callback: JavaScriptObject = null  # Kept alive while the browser file picker is open.


## Writes the full game state. Call after camp, quest steps and battles (autosave points).
func save_game(state: Dictionary) -> bool:
	var payload := state.duplicate(true)
	payload["save_version"] = SAVE_VERSION
	payload["saved_at_unix"] = int(Time.get_unix_time_from_system())
	var ok := _write_text(SAVE_PATH, JSON.stringify(payload, "\t"))
	if ok:
		_set_unsaved(false)
	_emit_bus("game_saved", ok)
	return ok


## Returns the saved state, or {} when there is no valid save.
func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	return parse_save_text(FileAccess.get_file_as_string(SAVE_PATH))


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## Call when progress changes but is not saved yet; on Web the browser then warns before the tab closes.
func mark_unsaved() -> void:
	_set_unsaved(true)


## Returns the parsed save, or {} if the text is not a save this version can read.
func parse_save_text(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary):
		return {}
	var version: int = int((data as Dictionary).get("save_version", -1))
	if version < 1 or version > SAVE_VERSION:
		return {}
	return data as Dictionary


## Validates a save file's text and replaces the current save with it.
func import_save_from_text(text: String) -> bool:
	var data := parse_save_text(text)
	var ok := not data.is_empty() and _write_text(SAVE_PATH, JSON.stringify(data, "\t"))
	_emit_bus("save_imported", ok)
	return ok


## Web: downloads the save as a .json file. Desktop: copies it next to the user data folder.
func export_save() -> bool:
	if not has_save():
		return false
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), EXPORT_FILE_NAME, "application/json")
		return true
	return _write_text("user://" + EXPORT_FILE_NAME, text)


## Web only: opens the browser file picker; the result arrives through EventBus.save_imported.
func request_import_file() -> void:
	if not OS.has_feature("web"):
		push_warning("SaveManager: request_import_file() is Web-only; use import_save_from_text() on desktop.")
		return
	var window = JavaScriptBridge.get_interface("window")  # Untyped: JS methods are resolved at runtime.
	if window == null:
		return
	_import_callback = JavaScriptBridge.create_callback(_on_web_file_read)
	window.murimImportSave(_import_callback)


func _on_web_file_read(args: Array) -> void:
	if args.is_empty():
		return
	import_save_from_text(String(args[0]))


func _write_text(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: cannot write %s (error %d)" % [path, FileAccess.get_open_error()])
		return false
	file.store_string(text)
	file.close()  # Closing flushes; on Web this also syncs user:// to IndexedDB.
	return true


# Looks EventBus up at runtime so SaveManager also works outside the autoload tree (headless tests).
func _emit_bus(signal_name: StringName, value: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var bus: Node = tree.root.get_node_or_null("EventBus") if tree != null else null
	if bus != null:
		bus.emit_signal(signal_name, value)


func _set_unsaved(value: bool) -> void:
	has_unsaved_progress = value
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.murimHasUnsavedProgress = %s;" % ("true" if value else "false"))
