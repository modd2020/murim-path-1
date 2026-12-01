class_name CombatHUD
extends CanvasLayer
## Mouse-driven combat HUD (Korean murim manhwa look: aged parchment, gold trim, black ink).
##   Bottom-left   — active unit profile, HP / Personal Qi bars, status chips, Bag / Party / Manual
##   Bottom-center — skill bar: Q basic attack, 1-5 class skills (DataManager), R defend stance
##   Bottom-right  — 4 quick-item slots with counts, End Turn
##   Top-center    — turn order, active unit highlighted
##   World bar     — name + HP/Qi bars above the unit under the mouse
## The HUD only READS unit state; every request goes out through EventBus (CLAUDE.md rule).
## Only panels and buttons catch the mouse — the full-screen root ignores it, so clicks on the
## battlefield pass through to the grid.

const PARCHMENT := Color(0.93, 0.87, 0.72, 0.96)
const PARCHMENT_DARK := Color(0.8, 0.71, 0.52, 1.0)
const PARCHMENT_LIGHT := Color(0.98, 0.94, 0.82, 1.0)
const GOLD := Color(0.78, 0.6, 0.22)
const INK := Color(0.1, 0.08, 0.06)
const INK_SOFT := Color(0.3, 0.24, 0.18)
const SEAL_RED := Color(0.62, 0.12, 0.1)
const DISABLED_BG := Color(0.55, 0.52, 0.46, 0.9)
const HP_COLOR := Color(0.72, 0.14, 0.12)
const QI_COLOR := Color(0.16, 0.42, 0.66)
const BAR_BG := Color(0.12, 0.1, 0.08, 0.85)
const TEAM_COLORS: Array[Color] = [Color(0.2, 0.4, 0.75), Color(0.7, 0.2, 0.15)]

const SKILL_SLOT_COUNT := 5
const QUICK_SLOT_COUNT := 4
const PANEL_NAMES: Array[String] = ["Bag", "Party", "Manual"]
const SKILL_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]

## Read-only references for display (unit_id -> BaseUnit). Set via bind_units().
var units_by_id: Dictionary = {}
var active_unit: BaseUnit
var hovered_unit: BaseUnit
var is_player_turn: bool = false
var can_act: bool = false
var move_points: int = 0
var input_locked: bool = false
var battle_over: bool = false
var targeting_mode: String = "move"
var targeting_skill_id: String = ""
var quick_slots: Array = []
var turn_order_ids: Array[String] = []
var active_unit_id: String = ""

var root: Control
var portrait: TextureRect
var name_label: Label
var class_label: Label
var turn_state_label: Label
var hp_bar: ProgressBar
var qi_bar: ProgressBar
var status_strip: HFlowContainer
var panel_buttons: Dictionary = {}  # name -> Button
var basic_button: Button
var defend_button: Button
var skill_buttons: Array[Button] = []
var skill_slot_ids: Array[String] = []  # skill id per slot ("" = empty)
var item_buttons: Array[Button] = []
var end_turn_button: Button
var cancel_panel: PanelContainer  ## Shown only while aiming a skill / basic attack.
var cancel_button: Button
var cancel_hint_label: Label
var turn_order_box: HBoxContainer
var turn_chips: Dictionary = {}  # unit_id -> PanelContainer
var banner_label: Label
var tooltip: PanelContainer
var tooltip_label: Label
var world_bar: PanelContainer
var world_bar_name: Label
var world_bar_hp: ProgressBar
var world_bar_qi: ProgressBar

var _portrait_cache: Dictionary = {}


func _ready() -> void:
	layer = 10
	_build()
	_connect_bus()
	_refresh_all()


func _process(_delta: float) -> void:
	_update_world_bar_position()


## Gives the HUD read-only access to the battle's units (for names, bars, portraits).
func bind_units(units: Array) -> void:
	units_by_id.clear()
	for u in units:
		if u is BaseUnit:
			units_by_id[(u as BaseUnit).unit_id] = u
	_refresh_all()


# --- EventBus wiring ---

func _bus() -> Node:
	return get_node_or_null("/root/EventBus")


func _connect_bus() -> void:
	var bus := _bus()
	if bus == null:
		push_warning("CombatHUD: EventBus autoload missing")
		return
	bus.turn_started.connect(_on_turn_started)
	bus.turn_order_changed.connect(_on_turn_order_changed)
	bus.unit_hp_changed.connect(_on_unit_stat_changed.unbind(3))
	bus.unit_qi_changed.connect(_on_unit_stat_changed.unbind(3))
	bus.status_applied.connect(_on_unit_stat_changed.unbind(2))
	bus.status_removed.connect(_on_unit_stat_changed.unbind(1))
	bus.unit_died.connect(_on_unit_died)
	bus.action_state_changed.connect(_on_action_state_changed)
	bus.targeting_changed.connect(_on_targeting_changed)
	bus.quick_slots_changed.connect(_on_quick_slots_changed)
	bus.unit_hovered.connect(_on_unit_hovered)
	bus.battle_ended.connect(_on_battle_ended)
	bus.action_cancelled.connect(_on_action_cancelled)


func _on_turn_started(_round: int, unit_id: String, player_turn: bool) -> void:
	active_unit = units_by_id.get(unit_id)
	active_unit_id = unit_id
	is_player_turn = player_turn
	can_act = player_turn
	targeting_mode = "move"
	targeting_skill_id = ""
	_refresh_all()


func _on_turn_order_changed(ids: Array[String], active_id: String) -> void:
	turn_order_ids = ids.duplicate()
	active_unit_id = active_id
	_rebuild_turn_order()


func _on_unit_stat_changed(unit_id: String) -> void:
	if active_unit and unit_id == active_unit.unit_id:
		_refresh_profile()
		_refresh_action_buttons()
	if hovered_unit and unit_id == hovered_unit.unit_id:
		_refresh_world_bar()


func _on_unit_died(unit_id: String) -> void:
	_on_unit_stat_changed(unit_id)
	_rebuild_turn_order()


func _on_action_state_changed(unit_id: String, acts: bool, mp: int, locked: bool) -> void:
	if unit_id != active_unit_id:
		return
	can_act = acts
	move_points = mp
	input_locked = locked
	_refresh_profile()
	_refresh_action_buttons()


func _on_targeting_changed(mode: String, skill_id: String) -> void:
	targeting_mode = mode
	targeting_skill_id = skill_id
	_refresh_action_buttons()


func _on_action_cancelled() -> void:
	targeting_mode = "move"
	targeting_skill_id = ""
	_refresh_action_buttons()


func _on_quick_slots_changed(slots: Array) -> void:
	quick_slots = slots.duplicate(true)
	_refresh_items()


func _on_unit_hovered(unit: Node) -> void:
	hovered_unit = unit as BaseUnit
	_refresh_world_bar()


func _on_battle_ended(winning_team: int) -> void:
	battle_over = true
	banner_label.text = "ชัยชนะ — VICTORY" if winning_team == 0 else "พ่ายแพ้ — DEFEAT"
	banner_label.visible = true
	_refresh_action_buttons()


# --- Requests (the only way the HUD affects combat) ---

func request_basic_attack() -> void:
	if not basic_button.disabled:
		_bus().basic_attack_requested.emit()


func request_skill_slot(slot: int) -> void:
	if slot < 0 or slot >= skill_buttons.size() or skill_buttons[slot].disabled:
		return
	var sid := skill_slot_ids[slot]
	# Clicking the skill that is already being aimed cancels targeting.
	_bus().skill_selected.emit("" if (targeting_mode == "skill" and targeting_skill_id == sid) else sid)


## Cancel button (mouse-only players): asks the battle to drop the current targeting.
func request_cancel() -> void:
	if is_targeting():
		_bus().action_cancel_requested.emit()


func is_targeting() -> bool:
	return targeting_mode == "skill" or targeting_mode == "attack"


func request_defend() -> void:
	if not defend_button.disabled:
		_bus().defend_stance_requested.emit()


func request_quick_item(slot: int) -> void:
	if slot >= 0 and slot < item_buttons.size() and not item_buttons[slot].disabled:
		_bus().quick_item_used.emit(slot)


func request_end_turn() -> void:
	if not end_turn_button.disabled:
		_bus().end_turn_requested.emit()


func request_panel(panel_name: String) -> void:
	_bus().hud_panel_requested.emit(panel_name)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	var key := (event as InputEventKey).physical_keycode
	var handled := true
	if key == KEY_Q:
		request_basic_attack()
	elif key == KEY_R:
		request_defend()
	elif key in SKILL_KEYS:
		request_skill_slot(SKILL_KEYS.find(key))
	elif key in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB]:
		request_end_turn()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


# --- Refresh ---

func _refresh_all() -> void:
	if root == null:
		return
	_refresh_profile()
	_refresh_skill_slots()
	_refresh_action_buttons()
	_refresh_items()
	_rebuild_turn_order()
	_refresh_world_bar()


func _refresh_profile() -> void:
	var u := active_unit
	if u == null:
		name_label.text = "—"
		class_label.text = ""
		turn_state_label.text = ""
		hp_bar.value = 0
		qi_bar.value = 0
		_set_bar_text(hp_bar, "")
		_set_bar_text(qi_bar, "")
		portrait.texture = null
		_fill_status_strip(null)
		return
	name_label.text = u.display_name
	class_label.text = String(u.class_data.get("name_th", u.class_id))
	portrait.texture = _portrait_for(u)
	_set_bar(hp_bar, u.current_hp, u.max_hp, "HP %d / %d" % [u.current_hp, u.max_hp])
	_set_bar(qi_bar, u.current_qi, u.max_qi, "Qi %d / %d" % [u.current_qi, u.max_qi])
	if is_player_turn:
		turn_state_label.text = "เดิน %d ช่อง · แอ็กชัน: %s" % [move_points, "พร้อม" if can_act else "ใช้แล้ว"]
	else:
		turn_state_label.text = "เทิร์นศัตรู"
	_fill_status_strip(u)


func _refresh_skill_slots() -> void:
	var skills: Array[Dictionary] = []
	var dm := get_node_or_null("/root/DataManager")
	if dm and active_unit:
		skills = dm.get_skills_for_class(active_unit.class_id)
	skill_slot_ids.clear()
	for i in SKILL_SLOT_COUNT:
		var btn := skill_buttons[i]
		if i < skills.size():
			var s := skills[i]
			skill_slot_ids.append(String(s["id"]))
			_set_button_lines(btn, str(i + 1), String(s.get("name_th", s["id"])), "Qi %d" % int(s.get("qi_cost", 0)))
		else:
			skill_slot_ids.append("")
			_set_button_lines(btn, str(i + 1), "—", "")


func _refresh_action_buttons() -> void:
	if root == null:
		return
	_refresh_skill_slots()
	var interactive := is_player_turn and not input_locked and not battle_over \
		and active_unit != null and not active_unit.is_defeated()
	var acting := interactive and can_act
	var sealed := active_unit != null and _has_status_flag(active_unit, "disable_skills")

	basic_button.disabled = not acting
	defend_button.disabled = not acting
	_style_button(basic_button, targeting_mode == "attack")
	_style_button(defend_button, false)

	var dm := get_node_or_null("/root/DataManager")
	for i in SKILL_SLOT_COUNT:
		var btn := skill_buttons[i]
		var sid := skill_slot_ids[i]
		var skill: Dictionary = dm.get_skill_data(sid) if dm and sid != "" else {}
		var affordable := active_unit != null and not skill.is_empty() and active_unit.current_qi >= int(skill.get("qi_cost", 0))
		btn.disabled = not (acting and affordable and not sealed)
		_style_button(btn, targeting_mode == "skill" and targeting_skill_id == sid and sid != "")
	end_turn_button.disabled = not interactive
	_style_button(end_turn_button, false, true)
	_refresh_cancel_panel(interactive)
	_refresh_items()


func _refresh_cancel_panel(interactive: bool) -> void:
	cancel_panel.visible = interactive and is_targeting()
	if not cancel_panel.visible:
		return
	var what := "โจมตีปกติ"
	if targeting_mode == "skill":
		var dm := get_node_or_null("/root/DataManager")
		var skill: Dictionary = dm.get_skill_data(targeting_skill_id) if dm else {}
		what = String(skill.get("name_th", targeting_skill_id))
	cancel_hint_label.text = "กำลังเล็ง: %s" % what


func _refresh_items() -> void:
	if root == null:
		return
	var dm := get_node_or_null("/root/DataManager")
	var consumes := true
	if dm:
		consumes = bool(dm.get_combat_rule("item_use_consumes_action", true))
	var interactive := is_player_turn and not input_locked and not battle_over and active_unit != null \
		and not active_unit.is_defeated() and (can_act or not consumes)
	for i in QUICK_SLOT_COUNT:
		var btn := item_buttons[i]
		var slot: Dictionary = quick_slots[i] if i < quick_slots.size() and quick_slots[i] is Dictionary else {}
		var item: Dictionary = dm.get_item_data(String(slot.get("item_id", ""))) if dm and not slot.is_empty() else {}
		var count := int(slot.get("count", 0))
		if item.is_empty():
			_set_button_lines(btn, "", "ว่าง", "")
			btn.tooltip_text = ""
		else:
			_set_button_lines(btn, "", String(item.get("name_th", item["id"])), "x%d" % count)
			btn.tooltip_text = "%s\n%s" % [item.get("name_th", ""), item.get("description", "")]
		btn.disabled = item.is_empty() or count <= 0 or not interactive
		_style_button(btn, false)


func _fill_status_strip(u: BaseUnit) -> void:
	for c in status_strip.get_children():
		c.queue_free()
	if u == null:
		return
	var dm := get_node_or_null("/root/DataManager")
	for sid: String in u.statuses:
		var data: Dictionary = dm.get_status_data(sid) if dm else {}
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.add_theme_stylebox_override("panel", _box(SEAL_RED, GOLD, 1, 4, 3))
		chip.tooltip_text = "%s (%s)\n%s" % [data.get("name_th", sid), sid, data.get("description", "")]
		var lbl := _label("%s %d" % [data.get("name_th", sid), int(u.statuses[sid]["turns"])], 11, PARCHMENT_LIGHT)
		chip.add_child(lbl)
		status_strip.add_child(chip)
	for key: String in u.buffs:
		var bchip := PanelContainer.new()
		bchip.mouse_filter = Control.MOUSE_FILTER_PASS
		bchip.add_theme_stylebox_override("panel", _box(QI_COLOR, GOLD, 1, 4, 3))
		bchip.tooltip_text = "Buff: %s" % key
		bchip.add_child(_label("+" + key, 11, PARCHMENT_LIGHT))
		status_strip.add_child(bchip)


func _rebuild_turn_order() -> void:
	if turn_order_box == null:
		return
	for c in turn_order_box.get_children():
		c.queue_free()
	turn_chips.clear()
	for uid in turn_order_ids:
		var u: BaseUnit = units_by_id.get(uid)
		if u == null or u.is_defeated():
			continue
		var is_active := uid == active_unit_id
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var team_col := TEAM_COLORS[clampi(u.team, 0, 1)]
		chip.add_theme_stylebox_override("panel",
			_box(SEAL_RED if is_active else PARCHMENT, GOLD if is_active else team_col, 3 if is_active else 2, 5, 4))
		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 0)
		var pic := TextureRect.new()
		pic.texture = _portrait_for(u)
		pic.custom_minimum_size = Vector2(28, 36) * (1.25 if is_active else 1.0)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(pic)
		var lbl := _label("%s\n%d" % [u.display_name, u.get_initiative()], 10, PARCHMENT_LIGHT if is_active else INK)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(lbl)
		chip.add_child(vb)
		turn_order_box.add_child(chip)
		turn_chips[uid] = chip


func _refresh_world_bar() -> void:
	if world_bar == null:
		return
	var u := hovered_unit
	if u == null or not is_instance_valid(u):
		world_bar.visible = false
		return
	world_bar_name.text = u.display_name
	world_bar_name.add_theme_color_override("font_color", TEAM_COLORS[clampi(u.team, 0, 1)].darkened(0.2))
	_set_bar(world_bar_hp, u.current_hp, u.max_hp, "%d/%d" % [u.current_hp, u.max_hp])
	_set_bar(world_bar_qi, u.current_qi, u.max_qi, "%d/%d" % [u.current_qi, u.max_qi])
	world_bar.visible = true
	world_bar.reset_size()
	_update_world_bar_position()


func _update_world_bar_position() -> void:
	if world_bar == null or not world_bar.visible:
		return
	var u := hovered_unit
	var cam := get_viewport().get_camera_3d()
	if u == null or not is_instance_valid(u) or cam == null:
		world_bar.visible = false
		return
	var head := u.global_position + Vector3.UP * u.hover_height
	if cam.is_position_behind(head):
		world_bar.modulate.a = 0.0
		return
	world_bar.modulate.a = 1.0
	var p := cam.unproject_position(head)
	world_bar.position = (p - Vector2(world_bar.size.x * 0.5, world_bar.size.y + 6.0)).round()


# --- Tooltip ---

func _show_skill_tooltip(slot: int) -> void:
	var sid := skill_slot_ids[slot] if slot < skill_slot_ids.size() else ""
	var dm := get_node_or_null("/root/DataManager")
	var s: Dictionary = dm.get_skill_data(sid) if dm and sid != "" else {}
	if s.is_empty():
		_hide_tooltip()
		return
	var lines: Array[String] = []
	lines.append("%s  [%d]" % [s.get("name_th", sid), slot + 1])
	lines.append("Qi %d · ระยะ %s · พื้นที่ %s" % [int(s.get("qi_cost", 0)),
		("%d-%d" % [int(s.get("min_range", 1)), int(s.get("range", 0))]) if s.has("min_range") else str(int(s.get("range", 0))),
		s.get("aoe_shape", "single")])
	if float(s.get("dmg_mult", 0.0)) > 0.0:
		lines.append("ความเสียหาย %d%% (%s)" % [roundi(float(s["dmg_mult"]) * 100.0), s.get("scaling_stat", "")])
	if s.has("status_id"):
		var st: Dictionary = dm.get_status_data(String(s["status_id"]))
		lines.append("สถานะ: %s %d%% (ต้านด้วย %s)" % [st.get("name_th", s["status_id"]), int(s.get("base_chance", 0)), st.get("resist_stat", "?")])
	lines.append(String(s.get("description", "")))
	if active_unit and active_unit.current_qi < int(s.get("qi_cost", 0)):
		lines.append("⚠ Qi ไม่พอ (%d/%d)" % [active_unit.current_qi, int(s.get("qi_cost", 0))])
	if active_unit and _has_status_flag(active_unit, "disable_skills"):
		lines.append("⚠ ถูกผนึกลมปราณ ใช้สกิลไม่ได้")
	_show_tooltip("\n".join(lines), skill_buttons[slot])


func _show_basic_tooltip(is_defend: bool) -> void:
	var dm := get_node_or_null("/root/DataManager")
	var text := ""
	if is_defend:
		var cfg: Dictionary = dm.get_combat_rule("defend_stance", {}) if dm else {}
		text = "%s  [R]\n%s" % [cfg.get("name_th", "ตั้งรับ"), cfg.get("description", "")]
	else:
		var cfg2: Dictionary = dm.get_combat_rule("basic_attack", {}) if dm else {}
		text = "โจมตีพื้นฐาน  [Q]\nไม่ใช้ Qi · ระยะ %d · ความเสียหาย %d%% (%s)" % [int(cfg2.get("range", 1)),
			roundi(float(cfg2.get("dmg_mult", 1.0)) * 100.0), cfg2.get("scaling_stat", "STR")]
	_show_tooltip(text, defend_button if is_defend else basic_button)


func _show_tooltip(text: String, anchor: Control) -> void:
	tooltip_label.text = text
	tooltip.visible = true
	tooltip.reset_size()
	var r := anchor.get_global_rect()
	var vp := root.get_viewport_rect().size
	var pos := Vector2(r.get_center().x - tooltip.size.x * 0.5, r.position.y - tooltip.size.y - 10.0)
	tooltip.position = pos.clamp(Vector2(4, 4), vp - tooltip.size - Vector2(4, 4))


func _hide_tooltip() -> void:
	tooltip.visible = false


func is_tooltip_visible() -> bool:
	return tooltip.visible


# --- Build ---

func _build() -> void:
	root = Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_profile_panel()
	_build_skill_bar()
	_build_cancel_panel()
	_build_quick_panel()
	_build_turn_order()
	_build_tooltip()
	_build_world_bar()


func _anchor(panel: Control, preset: Control.LayoutPreset, margin: Vector2) -> void:
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	match preset:
		Control.PRESET_BOTTOM_LEFT:
			panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
			panel.offset_left += margin.x
			panel.offset_right += margin.x
			panel.offset_top -= margin.y
			panel.offset_bottom -= margin.y
		Control.PRESET_BOTTOM_RIGHT:
			panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
			panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			panel.offset_left -= margin.x
			panel.offset_right -= margin.x
			panel.offset_top -= margin.y
			panel.offset_bottom -= margin.y
		Control.PRESET_CENTER_BOTTOM:
			panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
			panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
			panel.offset_top -= margin.y
			panel.offset_bottom -= margin.y
		Control.PRESET_CENTER_TOP:
			panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
			panel.offset_top += margin.y
			panel.offset_bottom += margin.y


func _build_profile_panel() -> void:
	var panel := _panel("ProfilePanel")
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	panel.add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _box(PARCHMENT_DARK, GOLD, 2, 4, 2))
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(48, 72)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(portrait)
	top.add_child(frame)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	top.add_child(info)
	name_label = _label("—", 16, INK)
	info.add_child(name_label)
	class_label = _label("", 11, INK_SOFT)
	info.add_child(class_label)
	hp_bar = _bar(HP_COLOR, Vector2(160, 16))
	info.add_child(hp_bar)
	qi_bar = _bar(QI_COLOR, Vector2(160, 14))
	info.add_child(qi_bar)
	turn_state_label = _label("", 11, INK_SOFT)
	info.add_child(turn_state_label)

	status_strip = HFlowContainer.new()
	status_strip.custom_minimum_size = Vector2(230, 0)
	status_strip.add_theme_constant_override("h_separation", 3)
	status_strip.add_theme_constant_override("v_separation", 3)
	vb.add_child(status_strip)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4)
	vb.add_child(buttons)
	var labels := {"Bag": "ย่าม", "Party": "สหาย", "Manual": "ตำรา"}
	for pname in PANEL_NAMES:
		var b := _button(Vector2(72, 26))
		b.text = "%s %s" % [labels[pname], pname]
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(request_panel.bind(pname))
		buttons.add_child(b)
		panel_buttons[pname] = b
		_style_button(b, false)
	_anchor(panel, Control.PRESET_BOTTOM_LEFT, Vector2(12, 12))


func _build_skill_bar() -> void:
	var panel := _panel("SkillBar")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	panel.add_child(hb)

	basic_button = _slot_button(Vector2(74, 72))
	_set_button_lines(basic_button, "Q", "โจมตี", "Qi 0")
	basic_button.pressed.connect(request_basic_attack)
	basic_button.mouse_entered.connect(_show_basic_tooltip.bind(false))
	basic_button.mouse_exited.connect(_hide_tooltip)
	hb.add_child(basic_button)

	for i in SKILL_SLOT_COUNT:
		var b := _slot_button(Vector2(74, 72))
		b.pressed.connect(request_skill_slot.bind(i))
		b.mouse_entered.connect(_show_skill_tooltip.bind(i))
		b.mouse_exited.connect(_hide_tooltip)
		hb.add_child(b)
		skill_buttons.append(b)
		skill_slot_ids.append("")

	defend_button = _slot_button(Vector2(74, 72))
	_set_button_lines(defend_button, "R", "ตั้งรับ", "Qi 0")
	defend_button.pressed.connect(request_defend)
	defend_button.mouse_entered.connect(_show_basic_tooltip.bind(true))
	defend_button.mouse_exited.connect(_hide_tooltip)
	hb.add_child(defend_button)
	_anchor(panel, Control.PRESET_CENTER_BOTTOM, Vector2(0, 12))


## Small Cancel strip floating just above the skill bar; visible only while targeting.
func _build_cancel_panel() -> void:
	cancel_panel = _panel("CancelPanel")
	cancel_panel.add_theme_stylebox_override("panel", _box(PARCHMENT, SEAL_RED, 2, 6, 4))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	cancel_panel.add_child(hb)
	cancel_hint_label = _label("", 12, INK)
	cancel_hint_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(cancel_hint_label)
	cancel_button = _button(Vector2(132, 26))
	cancel_button.text = "ยกเลิก · Cancel (Esc)"
	cancel_button.add_theme_font_size_override("font_size", 11)
	cancel_button.pressed.connect(request_cancel)
	hb.add_child(cancel_button)
	_style_button(cancel_button, true)
	cancel_panel.visible = false
	_anchor(cancel_panel, Control.PRESET_CENTER_BOTTOM, Vector2(0, 112))


func _build_quick_panel() -> void:
	var panel := _panel("QuickPanel")
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	panel.add_child(hb)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	hb.add_child(grid)
	for i in QUICK_SLOT_COUNT:
		var b := _slot_button(Vector2(76, 60))
		b.pressed.connect(request_quick_item.bind(i))
		grid.add_child(b)
		item_buttons.append(b)
	end_turn_button = _button(Vector2(90, 124))
	end_turn_button.text = "จบเทิร์น\nEnd Turn\n[Enter]"
	end_turn_button.add_theme_font_size_override("font_size", 13)
	end_turn_button.pressed.connect(request_end_turn)
	hb.add_child(end_turn_button)
	_anchor(panel, Control.PRESET_BOTTOM_RIGHT, Vector2(12, 12))


func _build_turn_order() -> void:
	var panel := _panel("TurnOrder")
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	panel.add_child(vb)
	var title := _label("ลำดับเทิร์น", 11, INK_SOFT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	turn_order_box = HBoxContainer.new()
	turn_order_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_order_box.add_theme_constant_override("separation", 4)
	turn_order_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(turn_order_box)
	banner_label = _label("", 20, SEAL_RED)
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.visible = false
	vb.add_child(banner_label)
	_anchor(panel, Control.PRESET_CENTER_TOP, Vector2(0, 8))


func _build_tooltip() -> void:
	tooltip = PanelContainer.new()
	tooltip.name = "SkillTooltip"
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip.add_theme_stylebox_override("panel", _box(PARCHMENT_LIGHT, GOLD, 2, 6, 10))
	tooltip_label = _label("", 12, INK)
	tooltip_label.custom_minimum_size = Vector2(260, 0)
	tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tooltip.add_child(tooltip_label)
	tooltip.visible = false
	root.add_child(tooltip)


func _build_world_bar() -> void:
	world_bar = PanelContainer.new()
	world_bar.name = "WorldBar"
	world_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_bar.add_theme_stylebox_override("panel", _box(PARCHMENT, GOLD, 1, 4, 4))
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	world_bar.add_child(vb)
	world_bar_name = _label("", 12, INK)
	world_bar_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(world_bar_name)
	world_bar_hp = _bar(HP_COLOR, Vector2(110, 11), 9)
	vb.add_child(world_bar_hp)
	world_bar_qi = _bar(QI_COLOR, Vector2(110, 9), 8)
	vb.add_child(world_bar_qi)
	world_bar.visible = false
	root.add_child(world_bar)


# --- Widget helpers ---

func _box(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 3
	return sb


func _panel(panel_name: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = panel_name
	p.mouse_filter = Control.MOUSE_FILTER_STOP  # panel area blocks clicks; everything else passes
	p.add_theme_stylebox_override("panel", _box(PARCHMENT, GOLD, 3, 8, 8))
	root.add_child(p)
	return p


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _bar(fill: Color, min_size: Vector2, font_size: int = 11) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = min_size
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = BAR_BG
	bg.set_corner_radius_all(3)
	bg.border_color = GOLD.darkened(0.3)
	bg.set_border_width_all(1)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(3)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	var txt := _label("", font_size, PARCHMENT_LIGHT)
	txt.name = "Text"
	txt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	txt.add_theme_color_override("font_outline_color", INK)
	txt.add_theme_constant_override("outline_size", 3)
	b.add_child(txt)
	return b


func _set_bar(b: ProgressBar, value: int, max_value: int, text: String) -> void:
	b.max_value = maxi(1, max_value)
	b.value = value
	_set_bar_text(b, text)


func _set_bar_text(b: ProgressBar, text: String) -> void:
	(b.get_node("Text") as Label).text = text


func _button(min_size: Vector2) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	return b


## Button with three stacked labels: hotkey / name (wraps) / cost.
func _slot_button(min_size: Vector2) -> Button:
	var b := _button(min_size)
	var vb := VBoxContainer.new()
	vb.name = "Lines"
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 4
	vb.offset_right = -4
	vb.offset_top = 3
	vb.offset_bottom = -3
	vb.add_theme_constant_override("separation", 0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	for part in ["Key", "Name", "Cost"]:
		var l := _label("", 10 if part != "Name" else 12, INK)
		l.name = part
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if part == "Name":
			l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			l.max_lines_visible = 2
		vb.add_child(l)
	b.add_child(vb)
	_style_button(b, false)
	return b


func _set_button_lines(b: Button, key: String, title: String, cost: String) -> void:
	var lines := b.get_node_or_null("Lines")
	if lines == null:
		b.text = title
		return
	(lines.get_node("Key") as Label).text = ("[%s]" % key) if key != "" else ""
	(lines.get_node("Name") as Label).text = title
	(lines.get_node("Cost") as Label).text = cost


func get_button_title(b: Button) -> String:
	var lines := b.get_node_or_null("Lines")
	return (lines.get_node("Name") as Label).text if lines else b.text


## Applies parchment / seal-red (selected) / greyed (disabled) styles and matching ink colors.
func _style_button(b: Button, selected: bool, emphasize: bool = false) -> void:
	var normal_bg := SEAL_RED if selected else (PARCHMENT_DARK if emphasize else PARCHMENT_LIGHT)
	b.add_theme_stylebox_override("normal", _box(normal_bg, GOLD, 2, 5, 4))
	b.add_theme_stylebox_override("hover", _box(SEAL_RED.lightened(0.15) if selected else PARCHMENT, GOLD.lightened(0.2), 3, 5, 4))
	b.add_theme_stylebox_override("pressed", _box(SEAL_RED, GOLD, 3, 5, 4))
	b.add_theme_stylebox_override("disabled", _box(DISABLED_BG, INK_SOFT, 1, 5, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var ink := PARCHMENT_LIGHT if selected else INK
	if b.disabled:
		ink = Color(0.25, 0.23, 0.2, 0.8)
	b.add_theme_color_override("font_color", ink)
	b.add_theme_color_override("font_disabled_color", Color(0.25, 0.23, 0.2, 0.8))
	b.add_theme_color_override("font_hover_color", PARCHMENT_LIGHT if selected else INK)
	b.add_theme_color_override("font_pressed_color", PARCHMENT_LIGHT)
	var lines := b.get_node_or_null("Lines")
	if lines:
		for l in lines.get_children():
			(l as Label).add_theme_color_override("font_color", ink if l.name != "Key" or selected or b.disabled else SEAL_RED)


func _portrait_for(u: BaseUnit) -> Texture2D:
	if u == null or u.sprite == null or u.sprite.texture == null:
		return null
	if _portrait_cache.has(u):
		return _portrait_cache[u]
	var tex := u.sprite.texture
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0, 0, float(tex.get_width()) / maxi(1, u.sprite.hframes), float(tex.get_height()) / maxi(1, u.sprite.vframes))
	_portrait_cache[u] = at
	return at


func _has_status_flag(u: BaseUnit, flag: String) -> bool:
	var dm := get_node_or_null("/root/DataManager")
	if dm == null:
		return false
	for sid: String in u.statuses:
		if bool(dm.get_status_data(sid).get(flag, false)):
			return true
	return false
