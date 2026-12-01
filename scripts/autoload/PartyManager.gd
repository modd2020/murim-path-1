extends Node
## Band & world state: money, rations, morale, satiety, time of day, inventory, roster (Sprint 5),
## plus faction relations, world flags, purchased intel, map location and sect base (Sprint 6).
## Everything here is what SaveManager writes to user://save_slot_1.json.
## Starting values come from camp_rules.json "starting_band" (DataManager) — nothing is hardcoded here.
## Only gameplay systems (CampManager, later shops/quests) call the mutators; UI scenes just read
## the state and listen to EventBus.band_resources_updated / time_of_day_changed.

var copper_cash: int = 0
var rations: int = 0
var band_morale: int = 0  ## 0-100 (limits from camp_rules.json)
var band_satiety: int = 0  ## 0-100, raised by cooking, lowered by waiting
var is_night: bool = false
var inventory: Dictionary = {}  # item_id -> count
var roster: Array[UnitStats] = []
## Active camp buffs from meals: [{id, name_th, stat_bonus, breakthrough_bonus?, battles, source_meal}]
var camp_buffs: Array[Dictionary] = []
## unit_id -> true once the member rested / meditated this day or night (reset when time passes).
var rested_this_period: Dictionary = {}
## faction_id -> relation (-100..100, limits from quests.json "factions").
var faction_relations: Dictionary = {}
## Story / world switches (quest rewards, intel reveals ...). JSON-safe values only.
var world_flags: Dictionary = {}
## Intel ids bought from the Information Guild (re-reading them is free).
var known_intel: Array[String] = []
## Current map node and position on it.
var location_node: String = ""
var location_position: Vector3 = Vector3.ZERO
## Sect base progress (established, name, level, facilities) — content arrives in later chapters.
var sect_base_state: Dictionary = {}


func _ready() -> void:
	reset_to_defaults()


func _dm() -> Node:
	return get_node_or_null("/root/DataManager")


func _bus() -> Node:
	return get_node_or_null("/root/EventBus")


## Rebuilds the band from camp_rules.json "starting_band".
func reset_to_defaults() -> void:
	var dm := _dm()
	var start: Dictionary = dm.get_camp_rule("starting_band", {}) if dm else {}
	copper_cash = int(start.get("copper_cash", 0))
	rations = int(start.get("rations", 0))
	band_morale = _clamp_morale(int(start.get("band_morale", 50)))
	band_satiety = _clamp_satiety(int(start.get("band_satiety", 50)))
	is_night = bool(start.get("is_night", false))
	inventory = (start.get("inventory", {}) as Dictionary).duplicate(true)
	for k: Variant in inventory.keys():
		inventory[k] = int(inventory[k])
	roster.clear()
	for entry: Variant in start.get("roster", []):
		if entry is Dictionary:
			var class_data: Dictionary = dm.get_class_data(String(entry.get("class_id", ""))) if dm else {}
			roster.append(UnitStats.from_roster_entry(entry, class_data))
	camp_buffs.clear()
	rested_this_period.clear()
	world_flags = (start.get("world_flags", {}) as Dictionary).duplicate(true)
	known_intel.clear()
	location_node = String(start.get("location_node", ""))
	var pos: Array = start.get("location_position", [0, 0, 0])
	location_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2])) if pos.size() == 3 else Vector3.ZERO
	sect_base_state = (start.get("sect_base_state", {}) as Dictionary).duplicate(true)
	faction_relations.clear()
	if dm:
		for f: Dictionary in dm.factions_by_id.values():
			faction_relations[String(f["id"])] = int(f.get("start_relation", 0))
	notify_changed()


# --- Read-only helpers ---

func get_item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func get_member(unit_id: String) -> UnitStats:
	for m in roster:
		if m.unit_id == unit_id:
			return m
	return null


func get_class_data_for(member: UnitStats) -> Dictionary:
	var dm := _dm()
	return dm.get_class_data(member.class_id) if dm and member else {}


func has_rested(member: UnitStats) -> bool:
	return member != null and rested_this_period.has(member.unit_id)


## Sum of a numeric key over all active camp buffs (e.g. "breakthrough_bonus").
func get_camp_buff_sum(key: String) -> float:
	var total := 0.0
	for b in camp_buffs:
		total += float(b.get(key, 0.0))
	return total


# --- Mutators (gameplay systems only) ---

func add_item(item_id: String, count: int = 1) -> void:
	inventory[item_id] = get_item_count(item_id) + count
	if int(inventory[item_id]) <= 0:
		inventory.erase(item_id)
	notify_changed()


## Removes count items; false (and no change) if the band doesn't have enough.
func remove_item(item_id: String, count: int = 1) -> bool:
	if get_item_count(item_id) < count:
		return false
	add_item(item_id, -count)
	return true


## Adds (or, with a negative amount, spends) copper. Spending more than the band has fails.
## Prefer EconomyManager (gold / silver / copper aware) over calling this directly.
func add_copper(amount: int) -> bool:
	if copper_cash + amount < 0:
		return false
	copper_cash += amount
	var bus := _bus()
	if bus and amount != 0:
		bus.money_changed.emit(copper_cash, amount)
	notify_changed()
	return true


func get_faction_relation(faction_id: String) -> int:
	return int(faction_relations.get(faction_id, 0))


## Changes a faction relation within its quests.json min/max. Returns the applied delta.
func change_faction_relation(faction_id: String, delta: int) -> int:
	var dm := _dm()
	var f: Dictionary = dm.get_faction_data(faction_id) if dm else {}
	var old := get_faction_relation(faction_id)
	var value := clampi(old + delta, int(f.get("min", -100)), int(f.get("max", 100)))
	faction_relations[faction_id] = value
	var bus := _bus()
	if bus and value != old:
		bus.faction_relation_changed.emit(faction_id, value, value - old)
	notify_changed()
	return value - old


func get_world_flag(flag: String, default_value: Variant = false) -> Variant:
	return world_flags.get(flag, default_value)


func set_world_flag(flag: String, value: Variant = true) -> void:
	var changed: bool = not world_flags.has(flag) or world_flags[flag] != value
	world_flags[flag] = value
	var bus := _bus()
	if bus and changed:
		bus.world_flag_changed.emit(flag, value)
	notify_changed()


func knows_intel(intel_id: String) -> bool:
	return known_intel.has(intel_id)


func add_known_intel(intel_id: String) -> void:
	if not known_intel.has(intel_id):
		known_intel.append(intel_id)
		notify_changed()


func set_location(node_id: String, position: Vector3 = Vector3.ZERO) -> void:
	location_node = node_id
	location_position = position
	notify_changed()


## Adds or uses rations. Using more than the band has fails.
func add_rations(amount: int) -> bool:
	if rations + amount < 0:
		return false
	rations += amount
	notify_changed()
	return true


func change_morale(delta: int) -> int:
	var old := band_morale
	band_morale = _clamp_morale(band_morale + delta)
	notify_changed()
	return band_morale - old


func change_satiety(delta: int) -> int:
	var old := band_satiety
	band_satiety = _clamp_satiety(band_satiety + delta)
	notify_changed()
	return band_satiety - old


## Replaces camp buffs beyond camp_buff_slots (oldest first) with the new one.
func add_camp_buff(buff: Dictionary) -> void:
	var dm := _dm()
	var slots := maxi(1, int(dm.get_camp_rule("camp_buff_slots", 1)) if dm else 1)
	camp_buffs.append(buff.duplicate(true))
	while camp_buffs.size() > slots:
		camp_buffs.pop_front()
	notify_changed()


func mark_rested(member: UnitStats) -> void:
	rested_this_period[member.unit_id] = true
	notify_changed()


## Sets the time of day; resets per-period rest and announces EventBus.time_of_day_changed.
func set_night(value: bool) -> void:
	var changed := value != is_night
	is_night = value
	rested_this_period.clear()
	if changed:
		var bus := _bus()
		if bus:
			bus.time_of_day_changed.emit(is_night)
	notify_changed()


func notify_changed() -> void:
	var bus := _bus()
	if bus:
		bus.band_resources_updated.emit()


func _clamp_morale(v: int) -> int:
	var dm := _dm()
	var lo := int(dm.get_camp_rule("band_morale_min", 0)) if dm else 0
	var hi := int(dm.get_camp_rule("band_morale_max", 100)) if dm else 100
	return clampi(v, lo, hi)


func _clamp_satiety(v: int) -> int:
	var dm := _dm()
	return clampi(v, 0, int(dm.get_camp_rule("band_satiety_max", 100)) if dm else 100)
