class_name CampUI
extends CanvasLayer
## Camp screen UI (Sprint 5). Parchment / gold trim / black ink, 100% mouse-driven.
##   Top     — band resources: copper, rations, morale, satiety, day / night, camp buff
##   Left    — roster cards (click to choose who the activity is for)
##   Right   — the current activity: Cook / Maintain / Treat / Meridian
##   Bottom  — mode tabs + "wait until nightfall"
##   Toast   — clear result message for every activity (gold = done, red = refused / failed)
## The UI never changes UnitStats or band state: it calls CampManager and redraws on
## EventBus.band_resources_updated / time_of_day_changed / camp_activity_completed.

signal member_selected(unit_id: String)  ## local: lets CampScene highlight the chosen sprite

const S := preload("res://scripts/ui/ManhwaStyle.gd")
const MODES: Array[String] = ["cook", "maintain", "treat", "meridian"]
const MODE_LABELS := {
	"cook": "ทำอาหาร (Cook)",
	"maintain": "ซ่อมบำรุง (Maintain)",
	"treat": "รักษาแผล (Treat)",
	"meridian": "ทะลวงชีพจร (Meridian)",
}
const LOG_LINES := 5
const TOAST_SECONDS := 4.0

var camp: CampManager
var current_mode: String = "cook"
var selected_unit_id: String = ""
var use_herb: bool = false
var use_supporter: bool = false
var last_result: Dictionary = {}

var root: Control
var copper_label: Label
var rations_label: Label
var morale_bar: ProgressBar
var satiety_bar: ProgressBar
var time_label: Label
var time_panel: PanelContainer
var buff_label: Label
var roster_box: VBoxContainer
var member_buttons: Dictionary = {}  # unit_id -> Button
var activity_title: Label
var activity_body: VBoxContainer
var action_buttons: Dictionary = {}  # "cook:<meal_id>", "repair:<item>", "treat:<med>", "rest", "meditate", "meridian"
var herb_check: CheckBox
var supporter_check: CheckBox
var chance_label: Label
var log_label: Label
var mode_buttons: Dictionary = {}  # mode -> Button
var wait_button: Button
var toast: PanelContainer
var toast_label: Label

var _log: Array[String] = []
var _toast_tween: Tween
var _refresh_queued: bool = false


func _ready() -> void:
	layer = 5
	_build()
	var bus := get_node_or_null("/root/EventBus")
	if bus:
		bus.band_resources_updated.connect(queue_refresh)
		bus.time_of_day_changed.connect(queue_refresh.unbind(1))
		bus.camp_activity_completed.connect(_on_activity_completed)
	refresh()


func bind(camp_manager: CampManager) -> void:
	camp = camp_manager
	if selected_unit_id == "" and not _party().roster.is_empty():
		selected_unit_id = (_party().roster[0] as UnitStats).unit_id
	refresh()


func _party() -> Node:
	return get_node("/root/PartyManager")


func _dm() -> Node:
	return get_node("/root/DataManager")


func selected_member() -> UnitStats:
	return _party().get_member(selected_unit_id)


# --- Requests (all gameplay goes through CampManager) ---

func set_mode(mode: String) -> void:
	if mode in MODES:
		current_mode = mode
		refresh()


func select_member(unit_id: String) -> void:
	if _party().get_member(unit_id) == null:
		return
	selected_unit_id = unit_id
	member_selected.emit(unit_id)
	refresh()


func request_cook(meal_id: String) -> Dictionary:
	return _show_result(camp.cook_meal(meal_id))


func request_repair(item_id: String) -> Dictionary:
	return _show_result(camp.repair_equipment(selected_member(), item_id))


func request_treat(medicine_id: String) -> Dictionary:
	return _show_result(camp.treat_injury(selected_member(), medicine_id))


func request_rest() -> Dictionary:
	return _show_result(camp.rest_unit(selected_member()))


func request_meditate() -> Dictionary:
	return _show_result(camp.meditate(selected_member()))


func request_breakthrough() -> Dictionary:
	var herb := _owned_herb_id() if use_herb else ""
	return _show_result(camp.attempt_meridian_breakthrough(selected_member(), herb, use_supporter))


func request_wait() -> Dictionary:
	return _show_result(camp.wait_until_night())


## First breakthrough herb the band owns ("" if none).
func _owned_herb_id() -> String:
	for herb in _dm().get_items_by_type("breakthrough_herb"):
		if _party().get_item_count(String(herb["id"])) > 0:
			return String(herb["id"])
	return ""


# --- Feedback ---

func _on_activity_completed(_activity: String, message: String) -> void:
	_log.append(message)
	while _log.size() > LOG_LINES:
		_log.pop_front()
	if log_label:
		log_label.text = "\n".join(_log)
	_show_toast(message, S.GOLD)


## Recolours the toast from the returned result: jade = success, red = refused / failed.
func _show_result(res: Dictionary) -> Dictionary:
	last_result = res
	var good := bool(res.get("ok", false)) and bool(res.get("success", true))
	_show_toast(String(res.get("message", "")), S.JADE if good else S.SEAL_RED)
	queue_refresh()
	return res


func _show_toast(message: String, border: Color) -> void:
	if toast == null:
		return
	toast_label.text = message
	toast.add_theme_stylebox_override("panel", S.box(S.PARCHMENT_LIGHT, border, 4, 8, 10))
	toast.visible = true
	toast.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	if is_inside_tree():
		_toast_tween = create_tween()
		_toast_tween.tween_interval(TOAST_SECONDS)
		_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.6)
		_toast_tween.tween_callback(func() -> void: toast.visible = false)


func is_toast_visible() -> bool:
	return toast != null and toast.visible and toast.modulate.a > 0.0


# --- Refresh (deferred so buttons are never freed inside their own pressed signal) ---

func queue_refresh() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		refresh.call_deferred()


func refresh() -> void:
	_refresh_queued = false
	if root == null:
		return
	_refresh_top_bar()
	_refresh_roster()
	_refresh_activity()
	for m in MODES:
		S.style_button(mode_buttons[m], m == current_mode)
	var night := bool(_party().is_night)
	wait_button.text = "รอจนรุ่งสาง (Wait for dawn)" if night else "รอจนถึงยามวิกาล (Wait for night)"
	wait_button.disabled = camp == null


func _refresh_top_bar() -> void:
	var p := _party()
	var econ := get_node_or_null("/root/EconomyManager")
	copper_label.text = "เงิน " + (econ.format_money(p.copper_cash) if econ else "%d อีแปะ" % p.copper_cash)
	rations_label.text = "เสบียง %d มื้อ" % p.rations
	S.set_bar(morale_bar, p.band_morale, int(_dm().get_camp_rule("band_morale_max", 100)), "ขวัญ %d" % p.band_morale)
	S.set_bar(satiety_bar, p.band_satiety, int(_dm().get_camp_rule("band_satiety_max", 100)), "อิ่ม %d" % p.band_satiety)
	var night := bool(p.is_night)
	time_label.text = "ยามวิกาล (Night)" if night else "กลางวัน (Day)"
	time_label.add_theme_color_override("font_color", S.PARCHMENT_LIGHT if night else S.INK)
	time_panel.add_theme_stylebox_override("panel",
		S.box(Color(0.12, 0.14, 0.3) if night else Color(0.98, 0.85, 0.45), S.GOLD, 2, 6, 4))
	var buffs: Array[String] = []
	for b: Dictionary in p.camp_buffs:
		buffs.append(String(b.get("name_th", b.get("id", ""))))
	buff_label.text = "บัฟแคมป์: " + (", ".join(buffs) if not buffs.is_empty() else "—")


func _refresh_roster() -> void:
	for c in roster_box.get_children():
		c.queue_free()
	member_buttons.clear()
	var p := _party()
	for m: UnitStats in p.roster:
		var cd: Dictionary = p.get_class_data_for(m)
		var b := S.button("", Vector2(236, 0))
		S.style_button(b, m.unit_id == selected_unit_id)
		b.pressed.connect(select_member.bind(m.unit_id))
		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 2)
		var ink := S.PARCHMENT_LIGHT if m.unit_id == selected_unit_id else S.INK
		vb.add_child(S.label("%s · %s" % [m.display_name, String(cd.get("name_th", m.class_id))], 12, ink))
		vb.add_child(S.label("ชีพจรขั้น %d · อาวุธ %d%%%s" % [m.meridian_stage, m.weapon_durability,
			(" · พักแล้ว" if p.has_rested(m) else "")], 11, ink))
		var hp := S.bar(S.HP_COLOR, Vector2(220, 12), 10)
		S.set_bar(hp, m.current_hp, m.get_max_hp(cd), "HP %d/%d" % [m.current_hp, m.get_max_hp(cd)])
		vb.add_child(hp)
		var qi := S.bar(S.QI_COLOR, Vector2(220, 12), 10)
		S.set_bar(qi, m.current_qi, m.get_max_qi(cd), "Qi %d/%d" % [m.current_qi, m.get_max_qi(cd)])
		vb.add_child(qi)
		var notes := _injury_names(m.lingering_injuries) + _injury_names(m.pending_statuses)
		if not notes.is_empty():
			vb.add_child(S.label("อาการ: " + ", ".join(notes), 11, S.SEAL_RED.lightened(0.5) if m.unit_id == selected_unit_id else S.SEAL_RED))
		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 6)
		margin.add_child(vb)
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_child(margin)
		b.custom_minimum_size.y = 74 + (16 if not notes.is_empty() else 0)
		roster_box.add_child(b)
		member_buttons[m.unit_id] = b


func _injury_names(ids: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id in ids:
		out.append(String(_dm().get_status_data(id).get("name_th", id)))
	return out


func _refresh_activity() -> void:
	for c in activity_body.get_children():
		c.queue_free()
	action_buttons.clear()
	herb_check = null
	supporter_check = null
	chance_label = null
	activity_title.text = MODE_LABELS[current_mode]
	match current_mode:
		"cook":
			_build_cook()
		"maintain":
			_build_maintain()
		"treat":
			_build_treat()
		"meridian":
			_build_meridian()


# --- Activity bodies ---

func _build_cook() -> void:
	var p := _party()
	activity_body.add_child(S.label("ปรุงอาหารให้ทั้งกลุ่ม · เพิ่มความอิ่ม ขวัญกำลังใจ และบัฟแคมป์", 11, S.INK_SOFT))
	for meal in _dm().get_items_by_type("meal"):
		var id := String(meal["id"])
		var cost := int(meal.get("rations_cost", 0))
		var needs := bool(meal.get("requires_ingredients", false))
		var have: int = p.get_item_count(id)
		var cost_txt := "เสบียง %d มื้อ · %s" % [cost, ("วัตถุดิบ %d ชุด" % have) if needs else "ไม่ต้องใช้วัตถุดิบ"]
		var eff := "อิ่ม +%d · ขวัญ +%d" % [int(meal.get("satiety_gain", 0)), int(meal.get("morale_gain", 0))]
		var buff: Dictionary = meal.get("camp_buff", {})
		if not buff.is_empty():
			eff += " · " + String(buff.get("name_th", ""))
		var ok: bool = camp != null and p.rations >= cost and (not needs or have > 0)
		_row(String(meal.get("name_th", id)), String(meal.get("description", "")), cost_txt + "\n" + eff,
			"ปรุง", request_cook.bind(id), ok, "cook:" + id)


func _build_maintain() -> void:
	var m := selected_member()
	if m == null:
		activity_body.add_child(S.label("เลือกสมาชิกทางซ้ายก่อน", 12))
		return
	var max_dur := int((_dm().get_camp_rule("repair", {}) as Dictionary).get("max_durability", 100))
	activity_body.add_child(S.label("อาวุธของ %s" % m.display_name, 13))
	var dur := S.bar(S.DURABILITY_COLOR, Vector2(340, 16))
	S.set_bar(dur, m.weapon_durability, max_dur, "ความทนทาน %d / %d" % [m.weapon_durability, max_dur])
	activity_body.add_child(dur)
	if camp:
		activity_body.add_child(S.label("โอกาสเปลืองวัสดุเพิ่ม %d%% (STR / AGI สูง = เปลืองน้อยลง)" %
			roundi(camp.get_extra_material_chance(m)), 11, S.INK_SOFT))
	for item in _dm().get_items_by_type("repair_material"):
		var id := String(item["id"])
		var have: int = _party().get_item_count(id)
		_row(String(item.get("name_th", id)), String(item.get("description", "")),
			"ฟื้นฟู +%d · มีในย่าม %d" % [int(item.get("repair_amount", 0)), have],
			"ซ่อม", request_repair.bind(id), camp != null and have > 0 and m.weapon_durability < max_dur, "repair:" + id)


func _build_treat() -> void:
	var m := selected_member()
	if m == null:
		activity_body.add_child(S.label("เลือกสมาชิกทางซ้ายก่อน", 12))
		return
	var injuries := _injury_names(m.lingering_injuries)
	activity_body.add_child(S.label("%s · อาการเรื้อรัง: %s" % [m.display_name,
		", ".join(injuries) if not injuries.is_empty() else "ไม่มี"], 13))
	if not m.pending_statuses.is_empty():
		activity_body.add_child(S.label("สถานะค้างถึงศึกหน้า: " + ", ".join(_injury_names(m.pending_statuses)), 11, S.SEAL_RED))
	for med in _dm().get_items_by_type("medicine"):
		var id := String(med["id"])
		var have: int = _party().get_item_count(id)
		var cures: Array = med.get("cures_injuries", [])
		var cure_ids: Array[String] = []
		cure_ids.assign(cures)
		var matches := cures.any(func(c: Variant) -> bool: return m.has_injury(String(c)))
		_row(String(med.get("name_th", id)), String(med.get("description", "")),
			"รักษา: %s · มีในย่าม %d" % [", ".join(_injury_names(cure_ids)), have],
			"ใช้ยา", request_treat.bind(id), camp != null and have > 0 and matches, "treat:" + id)
	var rested := bool(_party().has_rested(m))
	var rest: Dictionary = _dm().get_camp_rule("rest", {})
	var med_cfg: Dictionary = _dm().get_camp_rule("meditate", {})
	var once := " · ครั้งเดียวต่อช่วงเวลา" if bool(_dm().get_camp_rule("rest_once_per_period", true)) else ""
	_row("พักผ่อน (Rest)", "นอนพักข้างกองไฟ (อาการบอบช้ำภายในลดผลการฟื้นฟู)",
		"HP +%d%% · Qi +%d%%%s" % [roundi(float(rest.get("hp_pct", 0)) * 100), roundi(float(rest.get("qi_pct", 0)) * 100), once],
		"พัก", request_rest, camp != null and not rested, "rest")
	_row("เดินลมปราณ (Meditate)", "นั่งสมาธิที่ลานหิน ปรับลมปราณให้ไหลเวียน ล้างอาการลมปราณแตกซ่าน",
		"Qi +%d%%%s" % [roundi(float(med_cfg.get("qi_pct", 0)) * 100), once],
		"นั่งสมาธิ", request_meditate, camp != null and not rested, "meditate")


func _build_meridian() -> void:
	var m := selected_member()
	if m == null or camp == null:
		activity_body.add_child(S.label("เลือกสมาชิกทางซ้ายก่อน", 12))
		return
	var r: Dictionary = _dm().get_camp_rule("meridian", {})
	var max_stage := int(r.get("max_stage", 3))
	var cd: Dictionary = _party().get_class_data_for(m)
	activity_body.add_child(S.label("พิธีทะลวงชีพจรของ %s (ณ ลานนั่งสมาธิ)" % m.display_name, 13))
	var stage := S.bar(S.GOLD, Vector2(340, 16))
	S.set_bar(stage, m.meridian_stage, max_stage, "ชีพจรขั้น %d / %d" % [m.meridian_stage, max_stage])
	activity_body.add_child(stage)
	var need := ceili(m.get_max_qi(cd) * float(r.get("min_qi_pct", 0.5)))
	var qi := S.bar(S.QI_COLOR, Vector2(340, 14))
	S.set_bar(qi, m.current_qi, m.get_max_qi(cd), "Qi %d / %d (ต้องมีอย่างน้อย %d)" % [m.current_qi, m.get_max_qi(cd), need])
	activity_body.add_child(qi)

	var herb_id := _owned_herb_id()
	herb_check = S.check_box("ใช้โอสถทะลวงชีพจร (มี %d)" % (_party().get_item_count(herb_id) if herb_id != "" else 0))
	herb_check.disabled = herb_id == ""
	herb_check.button_pressed = use_herb and herb_id != ""
	herb_check.toggled.connect(func(on: bool) -> void:
		use_herb = on
		queue_refresh())
	activity_body.add_child(herb_check)
	var can_support := camp.has_eligible_supporter(m)
	supporter_check = S.check_box("มีผู้ช่วยเดินปราณ (สหายชีพจรขั้น %d ขึ้นไป)" % int(r.get("supporter_min_stage", 1)))
	supporter_check.disabled = not can_support
	supporter_check.button_pressed = use_supporter and can_support
	supporter_check.toggled.connect(func(on: bool) -> void:
		use_supporter = on
		queue_refresh())
	activity_body.add_child(supporter_check)

	var odds := camp.get_breakthrough_chance(m, herb_id if use_herb else "", use_supporter and can_support)
	chance_label = S.label("", 12)
	chance_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chance_label.custom_minimum_size.x = 340
	if bool(odds["max_stage_reached"]):
		chance_label.text = "ทะลวงชีพจรครบทุกขั้นแล้ว"
	else:
		var parts: Array[String] = ["พื้นฐาน %d" % roundi(odds["base"])]
		for key: String in ["stat", "injury", "herb", "supporter", "buff", "night"]:
			var v := float(odds[key])
			if v != 0.0:
				parts.append("%s %+d" % [{"stat": "ค่าพลัง INT/SPI", "injury": "บอบช้ำภายใน", "herb": "โอสถ",
					"supporter": "ผู้ช่วย", "buff": "บัฟแคมป์", "night": "ยามวิกาล"}[key], roundi(v)])
		chance_label.text = "โอกาสสำเร็จ %d%%\n%s\nล้มเหลว: ลมปราณแตกซ่าน หรือธาตุไฟเข้าแทรก (%d%%)" % [
			roundi(odds["chance"]), " · ".join(parts), roundi(float(r.get("failure_berserk_chance", 0)))]
	activity_body.add_child(chance_label)
	var btn := S.button("เริ่มพิธีทะลวงชีพจร", Vector2(340, 34), 13)
	S.style_button(btn, false, true)
	btn.disabled = bool(odds["max_stage_reached"]) or m.current_qi < need
	btn.pressed.connect(request_breakthrough)
	activity_body.add_child(btn)
	action_buttons["meridian"] = btn


## One activity entry: title, description, cost line and an action button.
func _row(title: String, desc: String, cost: String, btn_text: String, action: Callable, enabled: bool, key: String) -> void:
	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_stylebox_override("panel", S.box(S.PARCHMENT_LIGHT, S.GOLD.darkened(0.15), 1, 5, 6))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	row.add_child(hb)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 1)
	hb.add_child(vb)
	vb.add_child(S.label(title, 13))
	var d := S.label(desc, 10, S.INK_SOFT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 250
	vb.add_child(d)
	vb.add_child(S.label(cost, 10, S.SEAL_RED))
	var b := S.button(btn_text, Vector2(70, 32))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = not enabled
	S.style_button(b, false, true)
	b.pressed.connect(action)
	hb.add_child(b)
	activity_body.add_child(row)
	action_buttons[key] = b


# --- Build ---

func _build() -> void:
	root = Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_top_bar()
	_build_roster()
	_build_activity_panel()
	_build_bottom_bar()
	_build_toast()


func _place(c: Control, preset: Control.LayoutPreset, margin: Vector2) -> void:
	root.add_child(c)
	c.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	match preset:
		Control.PRESET_CENTER_TOP:
			c.grow_horizontal = Control.GROW_DIRECTION_BOTH
			c.offset_top += margin.y
			c.offset_bottom += margin.y
		Control.PRESET_TOP_LEFT:
			c.offset_left += margin.x
			c.offset_right += margin.x
			c.offset_top += margin.y
			c.offset_bottom += margin.y
		Control.PRESET_TOP_RIGHT:
			c.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			c.offset_left -= margin.x
			c.offset_right -= margin.x
			c.offset_top += margin.y
			c.offset_bottom += margin.y
		Control.PRESET_CENTER_BOTTOM:
			c.grow_horizontal = Control.GROW_DIRECTION_BOTH
			c.grow_vertical = Control.GROW_DIRECTION_BEGIN
			c.offset_top -= margin.y
			c.offset_bottom -= margin.y


func _build_top_bar() -> void:
	var p := S.panel("TopBar", 6)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	p.add_child(hb)
	copper_label = S.label("", 14)
	hb.add_child(copper_label)
	rations_label = S.label("", 14)
	hb.add_child(rations_label)
	morale_bar = S.bar(S.MORALE_COLOR, Vector2(120, 18))
	morale_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(morale_bar)
	satiety_bar = S.bar(S.SATIETY_COLOR, Vector2(120, 18))
	satiety_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(satiety_bar)
	time_panel = PanelContainer.new()
	time_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_label = S.label("", 13)
	time_panel.add_child(time_label)
	hb.add_child(time_panel)
	buff_label = S.label("", 12, S.INK_SOFT)
	hb.add_child(buff_label)
	_place(p, Control.PRESET_CENTER_TOP, Vector2(0, 8))


func _build_roster() -> void:
	var p := S.panel("RosterPanel", 6)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	p.add_child(vb)
	vb.add_child(S.label("สหายร่วมทาง (Band)", 14))
	roster_box = VBoxContainer.new()
	roster_box.add_theme_constant_override("separation", 4)
	vb.add_child(roster_box)
	_place(p, Control.PRESET_TOP_LEFT, Vector2(12, 64))


func _build_activity_panel() -> void:
	var p := S.panel("ActivityPanel", 8)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	p.add_child(vb)
	activity_title = S.label("", 16)
	vb.add_child(activity_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(370, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	vb.add_child(scroll)
	activity_body = VBoxContainer.new()
	activity_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	activity_body.add_theme_constant_override("separation", 5)
	scroll.add_child(activity_body)
	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sep)
	log_label = S.label("", 10, S.INK_SOFT)
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_label.custom_minimum_size = Vector2(370, 56)
	log_label.max_lines_visible = 4
	vb.add_child(log_label)
	_place(p, Control.PRESET_TOP_RIGHT, Vector2(12, 64))


func _build_bottom_bar() -> void:
	var p := S.panel("ModeBar", 6)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	p.add_child(hb)
	for m in MODES:
		var b := S.button(MODE_LABELS[m], Vector2(132, 40), 12)
		b.pressed.connect(set_mode.bind(m))
		hb.add_child(b)
		mode_buttons[m] = b
	var sep := VSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(sep)
	wait_button = S.button("", Vector2(200, 40), 12)
	S.style_button(wait_button, false, true)
	wait_button.pressed.connect(request_wait)
	hb.add_child(wait_button)
	_place(p, Control.PRESET_CENTER_BOTTOM, Vector2(0, 12))


func _build_toast() -> void:
	toast = PanelContainer.new()
	toast.name = "Toast"
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = S.label("", 14)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.custom_minimum_size.x = 340
	toast.add_child(toast_label)
	toast.visible = false
	_place(toast, Control.PRESET_CENTER_TOP, Vector2(0, 64))
