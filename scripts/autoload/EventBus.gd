extends Node
## Global signal bus for decoupled communication across systems (Combat <-> HUD, Camp, etc.).
## Emitters call EventBus.<signal>.emit(...); listeners connect without knowing each other.

# --- Turn flow ---
signal turn_started(round_number: int, active_unit_id: String, is_player_turn: bool)
signal turn_ended(round_number: int, active_unit_id: String)
signal round_started(round_number: int, turn_order_ids: Array[String])
signal turn_skipped(unit_id: String, reason: String)
signal battle_ended(winning_team: int)

# --- Unit state ---
signal unit_moved(unit_id: String, from_tile: Vector2i, to_tile: Vector2i)
signal unit_hp_changed(unit_id: String, current_hp: int, max_hp: int, delta: int)
signal unit_qi_changed(unit_id: String, current_qi: int, max_qi: int, delta: int)
signal unit_died(unit_id: String)
signal engagement_changed(unit_id: String, is_engaged: bool)

# --- Combat resolution ---
signal attack_resolved(attacker_id: String, target_id: String, result: Dictionary)
signal opportunity_attack_triggered(attacker_id: String, mover_id: String)
signal combat_log(message: String)

# --- Skills & statuses ---
signal skill_executed(caster_id: String, skill_id: String, target_ids: Array[String])
signal status_applied(target_id: String, status_id: String, duration: int)
signal status_resisted(target_id: String, status_id: String, chance: float)
signal status_removed(target_id: String, status_id: String)

# --- World / progression ---
signal day_night_toggled(is_night: bool)
signal meridian_breakthrough_completed(unit_id: String, new_stage: int, unlocked_class_ids: Array[String])
