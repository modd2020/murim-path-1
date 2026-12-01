class_name UnitStats
extends Resource
## Core 5-stat container and formula calculator (CLAUDE.md §4 / GDD §5).
## Class bonuses and Qi caps come from DataManager class data, never hardcoded.

const STAT_KEYS: Array[String] = ["STR", "AGI", "CON", "INT", "SPI"]

@export var strength: int = 5      # STR
@export var agility: int = 5       # AGI
@export var constitution: int = 5  # CON
@export var inner_qi: int = 5      # INT
@export var spirit: int = 5        # SPI
@export var meridian_stage: int = 0  ## 0 = blocked meridians … 3 (max stage comes from camp_rules.json).

@export_group("Band member (Sprint 5)")
## Identity of a roster member. Battle units keep using BaseUnit.unit_id / class_id.
@export var unit_id: String = ""
@export var display_name: String = ""
@export var class_id: String = ""
## Persistent injuries carried out of battle (status ids, e.g. "internal_injury"); cured in camp.
@export var lingering_injuries: Array[String] = []
## Statuses waiting for the next battle (e.g. "berserk" after a failed breakthrough).
@export var pending_statuses: Array[String] = []
@export_range(0, 100) var weapon_durability: int = 100
## Out-of-battle HP / Qi. -1 = full (resolved by clamp_vitals()).
@export var current_hp: int = -1
@export var current_qi: int = -1
## Skill passed down from a master / defeated rival (Sprint 6 save data; used by later sprints).
@export var inherited_skill_id: String = ""
## Equipped item ids by slot, e.g. {"weapon": "...", "armor": "..."}.
@export var equipment: Dictionary = {}


## Base stats plus the class's base_stat_bonus.
func get_total_stats(class_data: Dictionary = {}) -> Dictionary:
	var bonus: Dictionary = class_data.get("base_stat_bonus", {})
	return {
		"STR": strength + int(bonus.get("STR", 0)),
		"AGI": agility + int(bonus.get("AGI", 0)),
		"CON": constitution + int(bonus.get("CON", 0)),
		"INT": inner_qi + int(bonus.get("INT", 0)),
		"SPI": spirit + int(bonus.get("SPI", 0)),
	}


## Max HP = 50 + CON*10 + STR*2
func get_max_hp(class_data: Dictionary = {}) -> int:
	var t := get_total_stats(class_data)
	return 50 + int(t["CON"]) * 10 + int(t["STR"]) * 2


## Max Qi = 30 + INT*8 + SPI*2, capped by class max_qi_override while meridians are blocked (stage 0).
func get_max_qi(class_data: Dictionary = {}) -> int:
	var t := get_total_stats(class_data)
	var max_qi: int = 30 + int(t["INT"]) * 8 + int(t["SPI"]) * 2
	if meridian_stage <= 0 and class_data.has("max_qi_override"):
		max_qi = mini(max_qi, int(class_data["max_qi_override"]))
	return max_qi


## Keeps current HP / Qi inside 0..max (and turns the -1 "full" marker into the max).
func clamp_vitals(class_data: Dictionary = {}) -> void:
	var mhp := get_max_hp(class_data)
	var mqi := get_max_qi(class_data)
	current_hp = mhp if current_hp < 0 else mini(current_hp, mhp)
	current_qi = mqi if current_qi < 0 else mini(current_qi, mqi)


## Heals out of battle. Returns HP actually restored.
func heal_hp(amount: int, class_data: Dictionary = {}) -> int:
	clamp_vitals(class_data)
	var old := current_hp
	current_hp = clampi(current_hp + amount, 0, get_max_hp(class_data))
	return current_hp - old


## Changes Qi out of battle (negative = loss). Returns the actual change.
func change_qi(amount: int, class_data: Dictionary = {}) -> int:
	clamp_vitals(class_data)
	var old := current_qi
	current_qi = clampi(current_qi + amount, 0, get_max_qi(class_data))
	return current_qi - old


func has_injury(injury_id: String) -> bool:
	return lingering_injuries.has(injury_id)


## Removes the listed injuries the unit actually has. Returns the ones removed.
func remove_injuries(injury_ids: Array) -> Array[String]:
	var removed: Array[String] = []
	for id: Variant in injury_ids:
		if lingering_injuries.has(String(id)):
			lingering_injuries.erase(String(id))
			removed.append(String(id))
	return removed


## Raises the meridian stage by one (up to max_stage) and recalculates Max Qi.
## Stage 0 -> 1 lifts the Class 0 Novice max_qi_override cap. Current Qi is kept (clamped).
## Returns {"ok", "old_stage", "new_stage", "old_max_qi", "new_max_qi"}.
func advance_meridian_stage(class_data: Dictionary, max_stage: int) -> Dictionary:
	var old_stage := meridian_stage
	var old_max := get_max_qi(class_data)
	if meridian_stage >= max_stage:
		return {"ok": false, "old_stage": old_stage, "new_stage": old_stage, "old_max_qi": old_max, "new_max_qi": old_max}
	clamp_vitals(class_data)
	meridian_stage += 1
	clamp_vitals(class_data)
	return {"ok": true, "old_stage": old_stage, "new_stage": meridian_stage, "old_max_qi": old_max,
		"new_max_qi": get_max_qi(class_data)}


## Builds a roster member from a camp_rules.json "roster" entry.
static func from_roster_entry(entry: Dictionary, class_data: Dictionary = {}) -> UnitStats:
	var s := UnitStats.new()
	var st: Dictionary = entry.get("stats", {})
	s.strength = int(st.get("STR", s.strength))
	s.agility = int(st.get("AGI", s.agility))
	s.constitution = int(st.get("CON", s.constitution))
	s.inner_qi = int(st.get("INT", s.inner_qi))
	s.spirit = int(st.get("SPI", s.spirit))
	s.unit_id = String(entry.get("unit_id", ""))
	s.display_name = String(entry.get("display_name", s.unit_id))
	s.class_id = String(entry.get("class_id", ""))
	s.meridian_stage = int(entry.get("meridian_stage", 0))
	s.weapon_durability = int(entry.get("weapon_durability", 100))
	s.lingering_injuries.assign(entry.get("lingering_injuries", []))
	s.pending_statuses.assign(entry.get("pending_statuses", []))
	s.current_hp = roundi(s.get_max_hp(class_data) * float(entry.get("hp_pct", 1.0)))
	s.current_qi = roundi(s.get_max_qi(class_data) * float(entry.get("qi_pct", 1.0)))
	return s


## JSON-safe snapshot for SaveManager (roster entry of user://save_slot_1.json).
func to_save_dict() -> Dictionary:
	return {
		"unit_id": unit_id, "display_name": display_name, "class_id": class_id,
		"stats": {"STR": strength, "AGI": agility, "CON": constitution, "INT": inner_qi, "SPI": spirit},
		"meridian_stage": meridian_stage, "current_hp": current_hp, "current_qi": current_qi,
		"weapon_durability": weapon_durability, "lingering_injuries": lingering_injuries.duplicate(),
		"pending_statuses": pending_statuses.duplicate(), "inherited_skill_id": inherited_skill_id,
		"equipment": equipment.duplicate(true),
	}


## Rebuilds a member from to_save_dict() output (JSON numbers come back as floats -> int()).
static func from_save_dict(d: Dictionary) -> UnitStats:
	var s := UnitStats.new()
	var st: Dictionary = d.get("stats", {})
	s.strength = int(st.get("STR", s.strength))
	s.agility = int(st.get("AGI", s.agility))
	s.constitution = int(st.get("CON", s.constitution))
	s.inner_qi = int(st.get("INT", s.inner_qi))
	s.spirit = int(st.get("SPI", s.spirit))
	s.unit_id = String(d.get("unit_id", ""))
	s.display_name = String(d.get("display_name", s.unit_id))
	s.class_id = String(d.get("class_id", ""))
	s.meridian_stage = int(d.get("meridian_stage", 0))
	s.current_hp = int(d.get("current_hp", -1))
	s.current_qi = int(d.get("current_qi", -1))
	s.weapon_durability = int(d.get("weapon_durability", 100))
	s.lingering_injuries.assign(d.get("lingering_injuries", []))
	s.pending_statuses.assign(d.get("pending_statuses", []))
	s.inherited_skill_id = String(d.get("inherited_skill_id", ""))
	var eq: Variant = d.get("equipment", {})
	s.equipment = (eq as Dictionary).duplicate(true) if eq is Dictionary else {}
	return s


## Initiative = AGI + floor(SPI / 2)
func get_initiative(class_data: Dictionary = {}) -> int:
	var t := get_total_stats(class_data)
	return int(t["AGI"]) + floori(float(t["SPI"]) / 2.0)


## Resolves a stat key from JSON (e.g. "CON" or composite "CON_SPI_AVG") to a value.
func get_stat_value(stat_key: String, class_data: Dictionary = {}) -> float:
	var t := get_total_stats(class_data)
	if t.has(stat_key):
		return float(t[stat_key])
	if stat_key.ends_with("_AVG"):
		var parts := stat_key.trim_suffix("_AVG").split("_")
		var sum := 0.0
		for p in parts:
			if not t.has(p):
				push_warning("UnitStats: unknown stat '%s' in '%s'" % [p, stat_key])
				return 0.0
			sum += float(t[p])
		return sum / parts.size()
	push_warning("UnitStats: unknown stat key '%s'" % stat_key)
	return 0.0


## Chance (%) = clamp(base + (attacker_stat - defender_resist) * 2, 5, 95)
static func calculate_status_chance(base_chance: float, attacker_stat_value: float, defender_resist_value: float) -> float:
	return clampf(base_chance + (attacker_stat_value - defender_resist_value) * 2.0, 5.0, 95.0)


## Convenience: chance for a skill's status on a defender, using the skill's scaling_stat
## and the status's resist_stat from JSON. Returns 0 if the skill applies no status.
func calculate_skill_status_chance(skill: Dictionary, status: Dictionary, attacker_class: Dictionary,
		defender: UnitStats, defender_class: Dictionary) -> float:
	if not skill.has("status_id") or status.is_empty():
		return 0.0
	var atk := get_stat_value(String(skill.get("scaling_stat", "")), attacker_class)
	var res := defender.get_stat_value(String(status.get("resist_stat", "")), defender_class)
	return calculate_status_chance(float(skill.get("base_chance", 0)), atk, res)
