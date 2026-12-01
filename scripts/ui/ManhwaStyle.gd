class_name ManhwaStyle
extends RefCounted
## Shared look for code-built UIs (camp, later menus): aged parchment, gold trim, black ink,
## red-seal highlights. Same palette as CombatHUD. Static helpers only.

const PARCHMENT := Color(0.93, 0.87, 0.72, 0.96)
const PARCHMENT_DARK := Color(0.8, 0.71, 0.52, 1.0)
const PARCHMENT_LIGHT := Color(0.98, 0.94, 0.82, 1.0)
const GOLD := Color(0.78, 0.6, 0.22)
const INK := Color(0.1, 0.08, 0.06)
const INK_SOFT := Color(0.3, 0.24, 0.18)
const SEAL_RED := Color(0.62, 0.12, 0.1)
const JADE := Color(0.18, 0.45, 0.32)
const DISABLED_BG := Color(0.55, 0.52, 0.46, 0.9)
const DISABLED_INK := Color(0.25, 0.23, 0.2, 0.8)
const BAR_BG := Color(0.12, 0.1, 0.08, 0.85)
const HP_COLOR := Color(0.72, 0.14, 0.12)
const QI_COLOR := Color(0.16, 0.42, 0.66)
const MORALE_COLOR := Color(0.75, 0.5, 0.12)
const SATIETY_COLOR := Color(0.35, 0.55, 0.2)
const DURABILITY_COLOR := Color(0.45, 0.45, 0.5)


static func box(bg: Color, border: Color, border_w: int = 3, radius: int = 8, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 3
	return sb


## Parchment panel that blocks the mouse (only panels/buttons should catch clicks).
static func panel(panel_name: String, pad: int = 8) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = panel_name
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.add_theme_stylebox_override("panel", box(PARCHMENT, GOLD, 3, 8, pad))
	return p


static func label(text: String, size: int = 12, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func bar(fill: Color, min_size: Vector2, font_size: int = 11) -> ProgressBar:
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
	var txt := label("", font_size, PARCHMENT_LIGHT)
	txt.name = "Text"
	txt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	txt.add_theme_color_override("font_outline_color", INK)
	txt.add_theme_constant_override("outline_size", 3)
	b.add_child(txt)
	return b


static func set_bar(b: ProgressBar, value: float, max_value: float, text: String) -> void:
	b.max_value = maxf(1.0, max_value)
	b.value = value
	(b.get_node("Text") as Label).text = text


static func button(text: String, min_size: Vector2 = Vector2(0, 28), font_size: int = 12) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.add_theme_font_size_override("font_size", font_size)
	style_button(b, false)
	return b


## selected = red seal (active tab / chosen member); emphasize = darker parchment.
static func style_button(b: Button, selected: bool, emphasize: bool = false) -> void:
	var normal_bg := SEAL_RED if selected else (PARCHMENT_DARK if emphasize else PARCHMENT_LIGHT)
	b.add_theme_stylebox_override("normal", box(normal_bg, GOLD, 2, 5, 4))
	b.add_theme_stylebox_override("hover", box(SEAL_RED.lightened(0.15) if selected else PARCHMENT, GOLD.lightened(0.2), 3, 5, 4))
	b.add_theme_stylebox_override("pressed", box(SEAL_RED, GOLD, 3, 5, 4))
	b.add_theme_stylebox_override("disabled", box(DISABLED_BG, INK_SOFT, 1, 5, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", PARCHMENT_LIGHT if selected else INK)
	b.add_theme_color_override("font_disabled_color", DISABLED_INK)
	b.add_theme_color_override("font_hover_color", PARCHMENT_LIGHT if selected else INK)
	b.add_theme_color_override("font_pressed_color", PARCHMENT_LIGHT)


static func check_box(text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.add_theme_font_size_override("font_size", 12)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		c.add_theme_color_override(key, INK)
	c.add_theme_color_override("font_disabled_color", DISABLED_INK)
	return c
