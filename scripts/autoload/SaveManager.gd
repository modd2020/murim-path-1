extends Node
## Dynamic save DB (CLAUDE.md 2-tier persistence): user://save_slot_<n>.json. Autoload (Sprint 6).
## On the Web export Godot backs user:// with the browser's IndexedDB and syncs it when a file is
## closed, so plain FileAccess works there — no threads, no SharedArrayBuffer.
## Writes go to a .tmp file first and are then swapped in, so a crash mid-save never leaves a
## half-written slot. Loads are fully parsed and validated before any game state is touched.
## Saved: band_state, sect_base_state, roster, inventory, world_flags (+ factions, intel, quests).

const SAVE_VERSION := 1
const SAVE_DIR := "user://"
const SLOT_FILE_FORMAT := "save_slot_%d.json"
const TMP_SUFFIX := ".tmp"

var last_error: String = ""


func _party() -> Node:
	return get_node("/root/PartyManager")


func _quests() -> Node:
	return get_node_or_null("/root/QuestManager")


func _bus() -> Node:
	return get_node_or_null("/root/EventBus")


## "user://save_slot_1.json" for slot 1 (exact lowercase path — the Web build is case-sensitive).
func get_slot_path(slot: int = 1) -> String:
	return SAVE_DIR + SLOT_FILE_FORMAT % slot


func has_save(slot: int = 1) -> bool:
	return FileAccess.file_exists(get_slot_path(slot)) or FileAccess.file_exists(get_slot_path(slot) + TMP_SUFFIX)


func delete_save(slot: int = 1) -> void:
	for path in [get_slot_path(slot), get_slot_path(slot) + TMP_SUFFIX]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


# --- Save ---

## Snapshot of the whole game state as JSON-safe data.
func build_save_data() -> Dictionary:
	var p := _party()
	var roster: Array = []
	for m: UnitStats in p.roster:
		roster.append(m.to_save_dict())
	var econ := get_node_or_null("/root/EconomyManager")
	var q := _quests()
	return {
		"version": SAVE_VERSION,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"band_state": {
			"copper_cash": p.copper_cash,
			"money": econ.from_copper(p.copper_cash) if econ else {},
			"rations": p.rations,
			"band_morale": p.band_morale,
			"band_satiety": p.band_satiety,
			"is_night": p.is_night,
			"location_node": p.location_node,
			"location_position": [p.location_position.x, p.location_position.y, p.location_position.z],
			"camp_buffs": p.camp_buffs.duplicate(true),
			"rested_this_period": p.rested_this_period.keys(),
		},
		"sect_base_state": p.sect_base_state.duplicate(true),
		"roster": roster,
		"inventory": p.inventory.duplicate(true),
		"world_flags": p.world_flags.duplicate(true),
		"faction_relations": p.faction_relations.duplicate(true),
		"known_intel": p.known_intel.duplicate(),
		"quests": q.to_save_dict() if q else {},
	}


func save_game(slot: int = 1) -> bool:
	var path := get_slot_path(slot)
	var tmp := path + TMP_SUFFIX
	var text := JSON.stringify(build_save_data(), "\t")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return _fail(slot, "เปิดไฟล์บันทึกไม่ได้ (%s): %s" % [tmp, error_string(FileAccess.get_open_error())])
	f.store_string(text)
	f.close()  # closing flushes (and on Web, syncs IndexedDB)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		return _fail(slot, "บันทึกไม่สำเร็จ: %s" % error_string(err))
	last_error = ""
	var bus := _bus()
	if bus:
		bus.game_saved.emit(slot, path)
	return true


# --- Load ---

## Reads and validates a slot without touching game state. {} on failure (see last_error).
func read_save_data(slot: int = 1) -> Dictionary:
	var path := get_slot_path(slot)
	if not FileAccess.file_exists(path):
		path += TMP_SUFFIX  # a save interrupted after writing the temp file
		if not FileAccess.file_exists(path):
			last_error = "ไม่พบไฟล์บันทึก %s" % get_slot_path(slot)
			return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		last_error = "ไฟล์บันทึกเสียหาย (บรรทัด %d: %s)" % [json.get_error_line(), json.get_error_message()]
		return {}
	var data: Variant = json.data
	if not (data is Dictionary):
		last_error = "รูปแบบไฟล์บันทึกไม่ถูกต้อง"
		return {}
	var d: Dictionary = data
	var version := int(d.get("version", 0))
	if version < 1 or version > SAVE_VERSION:
		last_error = "เวอร์ชันไฟล์บันทึกไม่รองรับ (%d)" % version
		return {}
	for key: String in ["band_state", "roster", "inventory", "world_flags", "sect_base_state"]:
		if not d.has(key):
			last_error = "ไฟล์บันทึกขาดข้อมูล '%s'" % key
			return {}
	if not (d["band_state"] is Dictionary and d["roster"] is Array and d["inventory"] is Dictionary
			and d["world_flags"] is Dictionary and d["sect_base_state"] is Dictionary):
		last_error = "ชนิดข้อมูลในไฟล์บันทึกไม่ถูกต้อง"
		return {}
	return d


func load_game(slot: int = 1) -> bool:
	var d := read_save_data(slot)
	if d.is_empty():
		return _fail(slot, last_error)
	apply_save_data(d)
	last_error = ""
	var bus := _bus()
	if bus:
		bus.game_loaded.emit(slot)
	return true


## Writes validated save data into PartyManager / QuestManager.
func apply_save_data(d: Dictionary) -> void:
	var p := _party()
	var band: Dictionary = d["band_state"]
	p.copper_cash = maxi(0, int(band.get("copper_cash", 0)))
	p.rations = maxi(0, int(band.get("rations", 0)))
	p.band_morale = int(band.get("band_morale", p.band_morale))
	p.band_satiety = int(band.get("band_satiety", p.band_satiety))
	p.location_node = String(band.get("location_node", ""))
	var pos: Variant = band.get("location_position", [])
	p.location_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2])) if pos is Array and (pos as Array).size() == 3 else Vector3.ZERO
	p.camp_buffs.clear()
	for b: Variant in band.get("camp_buffs", []):
		if b is Dictionary:
			p.camp_buffs.append(b)
	p.sect_base_state = (d["sect_base_state"] as Dictionary).duplicate(true)
	p.roster.clear()
	for entry: Variant in d["roster"]:
		if entry is Dictionary:
			p.roster.append(UnitStats.from_save_dict(entry))
	p.inventory.clear()
	var inv: Dictionary = d["inventory"]
	for item_id: Variant in inv:
		if int(inv[item_id]) > 0:
			p.inventory[String(item_id)] = int(inv[item_id])
	p.world_flags = (d["world_flags"] as Dictionary).duplicate(true)
	var rel: Dictionary = d.get("faction_relations", {})
	for fid: Variant in rel:
		p.faction_relations[String(fid)] = int(rel[fid])
	p.known_intel.assign(d.get("known_intel", []))
	var q := _quests()
	if q:
		q.load_save_dict(d.get("quests", {}))
	p.set_night(bool(band.get("is_night", false)))  # announces time_of_day_changed if it differs
	p.rested_this_period.clear()
	for id: Variant in band.get("rested_this_period", []):
		p.rested_this_period[String(id)] = true
	p.notify_changed()


func _fail(slot: int, reason: String) -> bool:
	last_error = reason
	push_warning("SaveManager: " + reason)
	var bus := _bus()
	if bus:
		bus.save_failed.emit(slot, reason)
	return false
