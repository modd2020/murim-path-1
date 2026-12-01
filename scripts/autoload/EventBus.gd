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

# --- UI -> Combat requests (HUD never mutates units directly; the battle controller handles these) ---
signal skill_selected(skill_id: String)
signal basic_attack_requested()
signal defend_stance_requested()
signal quick_item_used(slot_index: int)
signal end_turn_requested()
signal hud_panel_requested(panel_name: String)
signal unit_hovered(unit: Node)  ## null when the pointer leaves all units.
signal action_cancel_requested()  ## HUD Cancel button: drop the current skill / attack targeting.

# --- Combat -> UI state ---
signal turn_order_changed(unit_ids: Array[String], active_unit_id: String)
signal action_state_changed(unit_id: String, can_act: bool, move_points: int, input_locked: bool)
signal targeting_changed(mode: String, skill_id: String)  ## mode: "move" | "attack" | "skill"
signal quick_slots_changed(slots: Array)  ## [{ "item_id": String, "count": int }, ...]
signal action_cancelled()  ## Targeting was cancelled (RMB click, Esc / ui_cancel, Cancel button, skill toggle).

# --- Band, camp & time of day (Sprint 5) ---
signal time_of_day_changed(is_night: bool)
signal band_resources_updated()  ## copper / rations / morale / satiety / inventory / roster / camp buff changed.
signal camp_activity_completed(activity_type: String, result_msg: String)  ## Also sent for refused activities.
signal meridian_breakthrough_result(unit_id: String, success: bool, new_stage: int)

# --- Economy & Information Guild (Sprint 6) ---
signal money_changed(total_copper: int, delta_copper: int)
signal item_bought(item_id: String, quantity: int, cost_copper: int)
signal item_sold(item_id: String, quantity: int, income_copper: int)
signal intel_purchased(intel_id: String)

# --- Quests & factions (Sprint 6) ---
signal quest_accepted(quest_id: String)
signal quest_progress_updated(quest_id: String, objective_index: int, current: int, required: int)
signal quest_completed(quest_id: String)  ## all objectives met — ready to turn in
signal quest_turned_in(quest_id: String, rewards: Dictionary)
signal faction_relation_changed(faction_id: String, value: int, delta: int)
signal enemy_defeated(enemy_tag: String)  ## battle -> quests (BaseUnit meta "quest_tag", else class_id)
signal world_flag_changed(flag: String, value: Variant)

# --- Save / load (Sprint 6) ---
signal game_saved(slot: int, path: String)
signal game_loaded(slot: int)
signal save_failed(slot: int, reason: String)

# --- World / progression ---
signal meridian_breakthrough_completed(unit_id: String, new_stage: int, unlocked_class_ids: Array[String])
