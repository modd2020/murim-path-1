extends "res://scripts/battle/TestBattleSprint3.gd"
## Sprint 4 sandbox: the Sprint 3 battle driven through CombatHUD.
## The HUD only emits EventBus requests; this controller validates them and calls the combat
## systems, then broadcasts UI state back (action_state_changed, targeting_changed, quick_slots_changed).
## Controls: HUD buttons or Q (attack) · 1-5 (skills) · R (defend) · Enter (end turn);
##   LMB on grid — move / target · Esc or RMB click — cancel targeting · Z/C or RMB drag — orbit · Wheel — zoom
##   P — toggle enemy AI · N — toggle night (debug) · Space — focus active unit · F5 — restart

@export var quick_slot_items: Array[String] = ["golden_wound_powder", "qi_gathering_pill", "clear_eye_salve", "tiger_bone_tonic"]
@export var quick_slot_counts: Array[int] = [2, 2, 1, 1]
## A right-button press counts as a "click" (cancel) rather than a camera-orbit drag when the
## pointer moved less than this many pixels and was released within rmb_click_max_time seconds.
@export var rmb_click_max_drag_px: float = 6.0
@export var rmb_click_max_time: float = 0.35

@onready var hud: CombatHUD = $CombatHUD

## Party quick-slot inventory for this battle: [{item_id, count}]. Owned here, displayed by the HUD.
var quick_slots: Array = []
var hovered_unit: BaseUnit
var _rmb_down: bool = false
var _rmb_drag_px: float = 0.0
var _rmb_down_msec: int = 0


func _ready() -> void:
	quick_slots.clear()
	for i in quick_slot_items.size():
		quick_slots.append({"item_id": quick_slot_items[i], "count": quick_slot_counts[i] if i < quick_slot_counts.size() else 0})
	super._ready()
	for u in players + enemies:
		u.show_overhead_stats = false
		u.refresh_label()
	hud.bind_units(players + enemies)

	var bus := get_node("/root/EventBus")
	bus.skill_selected.connect(_on_skill_selected)
	bus.basic_attack_requested.connect(_on_basic_attack_requested)
	bus.defend_stance_requested.connect(_on_defend_requested)
	bus.quick_item_used.connect(_on_quick_item_used)
	bus.end_turn_requested.connect(_on_end_turn_requested)
	bus.hud_panel_requested.connect(_on_hud_panel_requested)
	bus.action_cancel_requested.connect(cancel_action)
	_emit_quick_slots()


# --- Input: the HUD owns Q / 1-5 / R / Enter; the battlefield keeps mouse + a few debug keys ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _rmb_down:
			_rmb_drag_px += mm.relative.length()
		_update_hover(mm.position)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and _player_can_input():
			_on_left_click(mb.position)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_on_right_button(mb.pressed)
		return
	if event.is_action_pressed("ui_cancel", false, true):
		if cancel_action():
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_P:
			enemy_ai_enabled = not enemy_ai_enabled
			CombatRules.log_event("Enemy AI %s" % ("ON" if enemy_ai_enabled else "OFF (enemies pass)"))
		KEY_N:
			var party := get_node_or_null("/root/PartyManager")
			if party:
				party.set_night(not party.is_night)  # debug shortcut; in play, night comes from CampManager.wait_until_night()
		KEY_SPACE:
			if turn_manager.active_unit:
				cam.focus_target(turn_manager.active_unit.global_position)
		KEY_F5:
			get_tree().reload_current_scene()


## LMB: a self-target skill being aimed fires when the caster (its cell or its sprite) is clicked;
## everything else goes through the normal cell click.
func _on_left_click(screen_pos: Vector2) -> void:
	var c := grid.screen_to_cell(cam.get_camera(), screen_pos)
	var unit := turn_manager.active_unit
	if mode == Mode.SKILL and is_self_skill(executor.get_skill(selected_skill_id)):
		if c == unit.cell or get_unit_at_screen(screen_pos) == unit:
			cast_self_skill(selected_skill_id)
		return
	_on_cell_clicked(c)


## RMB press/release: a short, nearly still click cancels targeting; a drag is left to the camera orbit.
func _on_right_button(pressed: bool) -> void:
	if pressed:
		_rmb_down = true
		_rmb_drag_px = 0.0
		_rmb_down_msec = Time.get_ticks_msec()
		return
	if not _rmb_down:
		return
	_rmb_down = false
	var held := float(Time.get_ticks_msec() - _rmb_down_msec) / 1000.0
	if _rmb_drag_px <= rmb_click_max_drag_px and held <= rmb_click_max_time:
		cancel_action()


# --- Cancel ---

func is_targeting() -> bool:
	return mode == Mode.SKILL or mode == Mode.ATTACK


## Drops skill / basic-attack targeting: clears the selected skill and the target highlights,
## shows the active unit's walkable cells again and broadcasts EventBus.action_cancelled.
## Returns false when there was nothing to cancel.
func cancel_action() -> bool:
	if busy or not is_targeting():
		return false
	var was := selected_skill_id if mode == Mode.SKILL else "basic attack"
	selected_skill_id = ""
	set_mode(Mode.MOVE)  # clears target highlights, re-shows move cells, emits UI state
	CombatRules.log_event("Targeting cancelled (%s)" % was)
	get_node("/root/EventBus").action_cancelled.emit()
	return true


# --- EventBus requests from the HUD ---

## Self-target skills: aoe_shape "self" or range 0 (e.g. sword_1_wave_step).
func is_self_skill(skill: Dictionary) -> bool:
	return not skill.is_empty() and (String(skill.get("aoe_shape", "")) == "self" or int(skill.get("range", -1)) == 0)


func _on_skill_selected(skill_id: String) -> void:
	if not _player_can_input():
		return
	if skill_id == "" or (mode == Mode.SKILL and skill_id == selected_skill_id):
		cancel_action()  # HUD toggle: picking the skill being aimed again cancels it
		return
	var skill := executor.get_skill(skill_id)
	if skill.is_empty() or String(skill.get("class_id", "")) != turn_manager.active_unit.class_id:
		return
	if is_self_skill(skill):
		# Nothing to aim at: selecting it is the confirmation, it lands on the caster at once.
		cast_self_skill(skill_id)
		return
	selected_skill_id = skill_id
	set_mode(Mode.SKILL)


## Casts a self-target skill on the active unit and always leaves the controller back in MOVE mode
## (even if the cast is rejected), so movement and other skills never stay locked.
func cast_self_skill(skill_id: String) -> bool:
	var unit := turn_manager.active_unit
	if unit == null or busy:
		return false
	var ok: bool = await request_skill(skill_id, unit.cell)
	if mode != Mode.MOVE or selected_skill_id != "":
		selected_skill_id = ""
		set_mode(Mode.MOVE)
	return ok


func _on_basic_attack_requested() -> void:
	if not _player_can_input():
		return
	if mode == Mode.ATTACK:
		cancel_action()
	else:
		set_mode(Mode.ATTACK)


func _on_defend_requested() -> void:
	var unit := turn_manager.active_unit
	if not _player_can_input() or not turn_manager.can_act(unit):
		return
	_set_busy(true)
	var res := executor.execute_defend(unit)
	if res.get("ok", false):
		turn_manager.consume_action(unit)
	_set_busy(false)
	set_mode(Mode.MOVE)
	_after_action(unit)


func _on_quick_item_used(slot_index: int) -> void:
	var unit := turn_manager.active_unit
	if not _player_can_input() or slot_index < 0 or slot_index >= quick_slots.size():
		return
	var slot: Dictionary = quick_slots[slot_index]
	var consumes := bool(CombatRules.rule("item_use_consumes_action", true))
	if int(slot.get("count", 0)) <= 0 or (consumes and not turn_manager.can_act(unit)):
		return
	_set_busy(true)
	var res := executor.execute_item(unit, String(slot["item_id"]))
	if res.get("ok", false):
		slot["count"] = int(slot["count"]) - 1
		if consumes:
			turn_manager.consume_action(unit)
		_emit_quick_slots()
	_set_busy(false)
	_after_action(unit)


func _on_end_turn_requested() -> void:
	if _player_can_input():
		end_turn()


func _on_hud_panel_requested(panel_name: String) -> void:
	CombatRules.log_event("HUD panel '%s' requested (panel UI arrives in a later sprint)" % panel_name)


# --- Wrap Sprint 3 actions so the HUD locks while animations play ---

func request_move(target: Vector2i) -> bool:
	if busy:
		return false
	_emit_ui_state(true)
	var ok: bool = await super.request_move(target)
	_emit_ui_state()
	return ok


func request_basic_attack(target: Vector2i) -> bool:
	if busy:
		return false
	_emit_ui_state(true)
	var ok: bool = await super.request_basic_attack(target)
	_emit_ui_state()
	return ok


func request_skill(skill_id: String, target: Vector2i) -> bool:
	if busy:
		return false
	_emit_ui_state(true)
	var ok: bool = await super.request_skill(skill_id, target)
	_emit_ui_state()
	return ok


# --- UI state broadcast ---

func _refresh_highlights() -> void:
	super._refresh_highlights()
	_emit_ui_state()


func _set_busy(value: bool) -> void:
	busy = value
	_emit_ui_state()


func _emit_ui_state(force_locked: bool = false) -> void:
	var unit := turn_manager.active_unit
	var bus := get_node_or_null("/root/EventBus")
	if unit == null or bus == null:
		return
	bus.action_state_changed.emit(unit.unit_id, turn_manager.can_act(unit), turn_manager.get_move_points(unit),
		busy or force_locked)
	bus.targeting_changed.emit(String(Mode.keys()[mode]).to_lower(), selected_skill_id)


func _emit_quick_slots() -> void:
	var bus := get_node_or_null("/root/EventBus")
	if bus:
		bus.quick_slots_changed.emit(quick_slots.duplicate(true))


# --- Hover: unit under the mouse -> EventBus.unit_hovered (HUD shows the world HP/Qi bar) ---

func _update_hover(screen_pos: Vector2) -> void:
	super._update_hover(screen_pos)
	var u := get_unit_at_screen(screen_pos)
	if u != hovered_unit:
		hovered_unit = u
		get_node("/root/EventBus").unit_hovered.emit(u)


## Living unit whose on-screen sprite box contains screen_pos (closest to the camera wins).
func get_unit_at_screen(screen_pos: Vector2) -> BaseUnit:
	var camera := cam.get_camera()
	var best: BaseUnit = null
	var best_dist := INF
	for u in players + enemies:
		if u.is_defeated():
			continue
		var head := u.global_position + Vector3.UP * u.hover_height
		if camera.is_position_behind(u.global_position) or camera.is_position_behind(head):
			continue
		var feet_px := camera.unproject_position(u.global_position)
		var head_px := camera.unproject_position(head)
		var h := absf(feet_px.y - head_px.y)
		var w := h * 0.55
		var rect := Rect2(feet_px.x - w * 0.5, minf(head_px.y, feet_px.y), w, h)
		if rect.has_point(screen_pos):
			var d := camera.global_position.distance_to(u.global_position)
			if d < best_dist:
				best_dist = d
				best = u
	return best
