extends Node
## Band state (Sprint 5): money, rations, morale, satiety, time of day, inventory and roster.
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
func add_copper(amount: int) -> bool:
	if copper_cash + amount < 0:
		return false
	copper_cash += amount
	notify_changed()
	return true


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
