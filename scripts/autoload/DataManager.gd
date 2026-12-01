extends Node
## Static game database. Loads JSON from res://data/json/ into memory and exposes read-only getters.
## Rule (CLAUDE.md): never hardcode stats / multipliers / chances in scripts — read them from here.

const CLASSES_PATH := "res://data/json/classes.json"
const SKILLS_PATH := "res://data/json/skills.json"
const STATUSES_PATH := "res://data/json/statuses.json"
const ITEMS_PATH := "res://data/json/items.json"
const COMBAT_RULES_PATH := "res://data/json/combat_rules.json"
const CAMP_RULES_PATH := "res://data/json/camp_rules.json"
const QUESTS_PATH := "res://data/json/quests.json"
const ECONOMY_PATH := "res://data/json/economy.json"

var classes_by_id: Dictionary = {}
var skills_by_id: Dictionary = {}
var statuses_by_id: Dictionary = {}
var skills_by_class: Dictionary = {}  # class_id -> Array[Dictionary]
var items_by_id: Dictionary = {}
var combat_rules: Dictionary = {}
var camp_rules: Dictionary = {}
var quests_by_id: Dictionary = {}
var factions_by_id: Dictionary = {}
var chapters_by_id: Dictionary = {}
var economy: Dictionary = {}
var intel_by_id: Dictionary = {}
var is_loaded: bool = false


func _ready() -> void:
	load_all_data()


func load_all_data() -> bool:
	classes_by_id = _index_by_id(_read_json(CLASSES_PATH), "classes")
	skills_by_id = _index_by_id(_read_json(SKILLS_PATH), "skills")
	statuses_by_id = _index_by_id(_read_json(STATUSES_PATH), "statuses")
	items_by_id = _index_by_id(_read_json(ITEMS_PATH), "items")
	combat_rules = _read_json(COMBAT_RULES_PATH)
	camp_rules = _read_json(CAMP_RULES_PATH)
	var quest_db := _read_json(QUESTS_PATH)
	quests_by_id = _index_by_id(quest_db, "quests")
	factions_by_id = _index_by_id(quest_db, "factions")
	chapters_by_id = _index_by_id(quest_db, "chapters")
	economy = _read_json(ECONOMY_PATH)
	intel_by_id = _index_by_id(economy, "intel")

	skills_by_class.clear()
	for skill: Dictionary in skills_by_id.values():
		var class_id := String(skill.get("class_id", ""))
		if not skills_by_class.has(class_id):
			skills_by_class[class_id] = [] as Array[Dictionary]
		(skills_by_class[class_id] as Array[Dictionary]).append(skill)

	is_loaded = not (classes_by_id.is_empty() or skills_by_id.is_empty() or statuses_by_id.is_empty()
		or items_by_id.is_empty() or combat_rules.is_empty() or camp_rules.is_empty()
		or quests_by_id.is_empty() or economy.is_empty())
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


func get_item_data(item_id: String) -> Dictionary:
	return items_by_id.get(item_id, {})


## All items of one type ("meal", "medicine", "repair_material", "breakthrough_herb", "consumable"), in file order.
func get_items_by_type(item_type: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in items_by_id.values():
		if String(item.get("type", "")) == item_type:
			result.append(item)
	return result


## Camp / band constants (cooking, rest, repair, meridian ritual, starting band). See camp_rules.json.
func get_camp_rules() -> Dictionary:
	return camp_rules


func get_camp_rule(key: String, default_value: Variant = null) -> Variant:
	return camp_rules.get(key, default_value)


func get_quest_data(quest_id: String) -> Dictionary:
	return quests_by_id.get(quest_id, {})


## Quests in story order (chapter, then "order").
func get_all_quests() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	result.assign(quests_by_id.values())
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [String(a.get("chapter", "")), int(a.get("order", 0))] < [String(b.get("chapter", "")), int(b.get("order", 0))])
	return result


func get_faction_data(faction_id: String) -> Dictionary:
	return factions_by_id.get(faction_id, {})


func get_chapter_data(chapter_id: String) -> Dictionary:
	return chapters_by_id.get(chapter_id, {})


## Currency rates, shop and Information Guild settings. See economy.json.
func get_economy_rule(key: String, default_value: Variant = null) -> Variant:
	return economy.get(key, default_value)


func get_intel_data(intel_id: String) -> Dictionary:
	return intel_by_id.get(intel_id, {})


## Global combat constants (damage, hit chance, backstab, engagement...). See combat_rules.json.
func get_combat_rules() -> Dictionary:
	return combat_rules


func get_combat_rule(key: String, default_value: Variant = null) -> Variant:
	return combat_rules.get(key, default_value)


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
