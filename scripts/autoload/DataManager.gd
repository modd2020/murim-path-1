extends Node
## Static game database. Loads JSON from res://data/json/ into memory and exposes read-only getters.
## Rule (CLAUDE.md): never hardcode stats / multipliers / chances in scripts — read them from here.

const CLASSES_PATH := "res://data/json/classes.json"
const SKILLS_PATH := "res://data/json/skills.json"
const STATUSES_PATH := "res://data/json/statuses.json"
const APPEARANCE_PATH := "res://data/json/appearance.json"
const PALETTES_PATH := "res://data/json/palettes.json"
const BACKGROUNDS_PATH := "res://data/json/backgrounds.json"
const TRAITS_PATH := "res://data/json/traits.json"

var classes_by_id: Dictionary = {}
var skills_by_id: Dictionary = {}
var statuses_by_id: Dictionary = {}
var skills_by_class: Dictionary = {}  # class_id -> Array[Dictionary]
var appearance: Dictionary = {}  # whole appearance.json (sprite_spec, bodies, head_parts, ...)
var palettes: Dictionary = {}  # whole palettes.json
var body_sheets_by_id: Dictionary = {}
var presets_by_id: Dictionary = {}
var backgrounds_by_id: Dictionary = {}
var traits_by_id: Dictionary = {}
var trait_rules: Dictionary = {}
var is_loaded: bool = false


func _ready() -> void:
	load_all_data()


func load_all_data() -> bool:
	classes_by_id = _index_by_id(_read_json(CLASSES_PATH), "classes")
	skills_by_id = _index_by_id(_read_json(SKILLS_PATH), "skills")
	statuses_by_id = _index_by_id(_read_json(STATUSES_PATH), "statuses")

	skills_by_class.clear()
	for skill: Dictionary in skills_by_id.values():
		var class_id := String(skill.get("class_id", ""))
		if not skills_by_class.has(class_id):
			skills_by_class[class_id] = [] as Array[Dictionary]
		(skills_by_class[class_id] as Array[Dictionary]).append(skill)

	appearance = _read_json(APPEARANCE_PATH)
	body_sheets_by_id = _index_by_id(appearance, "body_sheets")
	presets_by_id = _index_by_id(appearance, "presets")
	palettes = _read_json(PALETTES_PATH)
	backgrounds_by_id = _index_by_id(_read_json(BACKGROUNDS_PATH), "backgrounds")
	var traits_root := _read_json(TRAITS_PATH)
	traits_by_id = _index_by_id(traits_root, "traits")
	trait_rules = traits_root.get("rules", {})

	is_loaded = not (classes_by_id.is_empty() or skills_by_id.is_empty() or statuses_by_id.is_empty()
		or body_sheets_by_id.is_empty() or presets_by_id.is_empty() or palettes.is_empty()
		or backgrounds_by_id.is_empty() or traits_by_id.is_empty())
	if not is_loaded:
		push_error("DataManager: one or more databases failed to load.")
	return is_loaded


# --- Getters (return empty Dictionary / Array when not found) ---

func get_class_data(class_id: String) -> Dictionary:
	return classes_by_id.get(class_id, {})


func get_all_class_ids() -> Array:
	return classes_by_id.keys()


func get_skill_data(skill_id: String) -> Dictionary:
	return skills_by_id.get(skill_id, {})


func get_skills_for_class(class_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.assign(skills_by_class.get(class_id, []))
	return result


func get_status_data(status_id: String) -> Dictionary:
	return statuses_by_id.get(status_id, {})


# --- Character appearance & creation ---

func get_sprite_spec() -> Dictionary:
	return appearance.get("sprite_spec", {})


## Frames per direction for one body sheet (sum of all animations).
func get_frames_per_direction() -> int:
	var total := 0
	for anim: Variant in get_sprite_spec().get("animations", []):
		total += int((anim as Dictionary).get("frames", 0))
	return total


func get_body_sheet_data(sheet_id: String) -> Dictionary:
	return body_sheets_by_id.get(sheet_id, {})


func get_preset_data(preset_id: String) -> Dictionary:
	return presets_by_id.get(preset_id, {})


## Returns the entry with this id from palettes.json list `list_key` (skin_tones, hair_colors, factions).
func get_palette_entry(list_key: String, entry_id: String) -> Dictionary:
	for entry: Variant in palettes.get(list_key, []):
		if entry is Dictionary and String((entry as Dictionary).get("id", "")) == entry_id:
			return entry
	return {}


func get_background_data(background_id: String) -> Dictionary:
	return backgrounds_by_id.get(background_id, {})


## bg_type: "upbringing" (protagonist childhood) or "recruit" (random band members).
func get_backgrounds_of_type(bg_type: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for bg: Dictionary in backgrounds_by_id.values():
		if String(bg.get("type", "")) == bg_type:
			result.append(bg)
	return result


func get_trait_data(trait_id: String) -> Dictionary:
	return traits_by_id.get(trait_id, {})


func get_traits_of_polarity(polarity: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for t: Dictionary in traits_by_id.values():
		if String(t.get("polarity", "")) == polarity:
			result.append(t)
	return result


# --- Internals ---

func _index_by_id(root: Dictionary, list_key: String) -> Dictionary:
	var out: Dictionary = {}
	for entry: Variant in root.get(list_key, []):
		if entry is Dictionary and (entry as Dictionary).has("id"):
			out[String(entry["id"])] = entry
		else:
			push_warning("DataManager: skipping entry without 'id' in '%s'." % list_key)
	return out


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DataManager: file not found: %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("DataManager: JSON parse error in %s at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if json.data is Dictionary:
		return json.data
	push_error("DataManager: root of %s is not an object." % path)
	return {}
