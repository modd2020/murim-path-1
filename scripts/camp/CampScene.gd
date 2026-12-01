extends Node3D
## Sprint 5 camp: 2.5D high-angle camp in the battle scenes' style — camp fire in the middle,
## a stone meditation ground, tents, trees and the band seated around the fire as 8-way sprites.
## Day / night lighting follows PartyManager.is_night through the DayNight node.
## Props are low-poly meshes built in code (placeholders until real models land in assets/models_3d).
## Controls: mouse only — LMB a member to select them (same as the roster cards), RMB drag / Q E
## orbit, wheel zoom.

const BASE_UNIT := preload("res://scenes/units/BaseUnit.tscn")

@export var member_colors: Array[Color] = [Color(0.25, 0.45, 0.85), Color(0.2, 0.65, 0.6), Color(0.75, 0.6, 0.2),
	Color(0.6, 0.3, 0.7), Color(0.5, 0.5, 0.5)]
@export var seat_radius: float = 2.7
@export var meditation_spot: Vector3 = Vector3(-1.2, 0.0, 5.0)
@export var fire_flicker: float = 0.12

@onready var cam: OrbitCamera3D = $OrbitCamera3D
@onready var camp: CampManager = $CampManager
@onready var day_night: DayNightLighting = $DayNight
@onready var ui: CampUI = $CampUI
@onready var props: Node3D = $Props
@onready var units_root: Node3D = $Units

var fire_light: OmniLight3D
var lantern: OmniLight3D
var flames: Array[MeshInstance3D] = []
var member_sprites: Dictionary = {}  # unit_id -> BaseUnit
var seats: Dictionary = {}  # unit_id -> Vector3 (place by the fire)
var selection_ring: MeshInstance3D
var _fire_range: float = 8.0
var _t: float = 0.0


func _ready() -> void:
	_build_props()
	var night_only: Array[Light3D] = [lantern]
	var dimmed: Array[Light3D] = [fire_light]
	day_night.set_lights(night_only, dimmed)
	_spawn_members()
	ui.member_selected.connect(_on_member_selected)
	ui.bind(camp)
	var bus := get_node("/root/EventBus")
	bus.meridian_breakthrough_result.connect(_on_breakthrough_result)
	bus.camp_activity_completed.connect(_on_activity)
	cam.focus_target(Vector3.ZERO)
	_on_member_selected(ui.selected_unit_id)


func _process(delta: float) -> void:
	_t += delta
	var f := 1.0 + sin(_t * 11.0) * fire_flicker * 0.6 + sin(_t * 23.0 + 1.3) * fire_flicker * 0.4
	for i in flames.size():
		var fl := flames[i]
		fl.scale = Vector3(1.0, f + sin(_t * (7.0 + i * 3.0)) * fire_flicker, 1.0)
	if fire_light:
		fire_light.omni_range = _fire_range * (0.95 + (f - 1.0) * 0.5)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var id := get_member_at_screen(mb.position)
			if id != "":
				ui.select_member(id)
				get_viewport().set_input_as_handled()


## Member whose sprite box on screen contains screen_pos ("" if none).
func get_member_at_screen(screen_pos: Vector2) -> String:
	var camera := cam.get_camera()
	var best := ""
	var best_d := INF
	for id: String in member_sprites:
		var u: BaseUnit = member_sprites[id]
		var head := u.global_position + Vector3.UP * u.hover_height
		if camera.is_position_behind(u.global_position) or camera.is_position_behind(head):
			continue
		var feet_px := camera.unproject_position(u.global_position)
		var head_px := camera.unproject_position(head)
		var h := absf(feet_px.y - head_px.y)
		var rect := Rect2(feet_px.x - h * 0.275, minf(head_px.y, feet_px.y), h * 0.55, h)
		if rect.has_point(screen_pos):
			var d := camera.global_position.distance_to(u.global_position)
			if d < best_d:
				best_d = d
				best = id
	return best


# --- Band sprites ---

func _spawn_members() -> void:
	var roster: Array = get_node("/root/PartyManager").roster
	for i in roster.size():
		var m: UnitStats = roster[i]
		var u: BaseUnit = BASE_UNIT.instantiate()
		u.name = m.unit_id
		u.unit_id = m.unit_id
		u.display_name = m.display_name
		u.class_id = m.class_id
		u.stats = m  # display only; BaseUnit keeps its own copy
		u.team = 0
		u.show_overhead_stats = false
		u.placeholder_color = member_colors[i % member_colors.size()]
		u.camera_node = cam
		var a := PI * 0.75 + TAU * float(i) / float(maxi(roster.size(), 1))
		var seat := Vector3(cos(a), 0.0, sin(a)) * seat_radius
		seats[m.unit_id] = seat
		units_root.add_child(u)
		u.global_position = seat
		u.facing_dir = (-seat).normalized()
		member_sprites[m.unit_id] = u


func _on_member_selected(unit_id: String) -> void:
	var u: BaseUnit = member_sprites.get(unit_id)
	selection_ring.visible = u != null
	if u:
		selection_ring.global_position = u.global_position + Vector3.UP * 0.04


## Rest / meditation / the ritual: the member walks to the meditation ground (or back to the fire).
func _on_activity(activity: String, _msg: String) -> void:
	if activity in [CampManager.ACT_MEDITATE, CampManager.ACT_MERIDIAN]:
		_walk_to(ui.selected_unit_id, meditation_spot + Vector3(0, 0.2, 0))
	elif activity in [CampManager.ACT_REST, CampManager.ACT_COOK]:
		_walk_to(ui.selected_unit_id, seats.get(ui.selected_unit_id, Vector3.ZERO))


func _walk_to(unit_id: String, target: Vector3) -> void:
	var u: BaseUnit = member_sprites.get(unit_id)
	if u == null or u.global_position.distance_to(target) < 0.05:
		return
	var dir := target - u.global_position
	dir.y = 0.0
	if dir.length() > 0.01:
		u.facing_dir = dir.normalized()
	u.play_state(BaseUnit.AnimState.WALK)
	var tw := create_tween()
	tw.tween_property(u, "global_position", target, clampf(dir.length() / 4.0, 0.2, 1.5))
	tw.tween_callback(func() -> void:
		u.play_state(BaseUnit.AnimState.IDLE)
		if unit_id == ui.selected_unit_id:
			_on_member_selected(unit_id))


## Gold burst for a breakthrough, red for qi deviation.
func _on_breakthrough_result(unit_id: String, success: bool, _new_stage: int) -> void:
	var burst := OmniLight3D.new()
	burst.light_color = Color(1.0, 0.85, 0.35) if success else Color(0.9, 0.15, 0.1)
	burst.omni_range = 5.0
	burst.light_energy = 0.0
	props.add_child(burst)
	burst.global_position = meditation_spot + Vector3.UP * 1.5
	var tw := create_tween()
	tw.tween_property(burst, "light_energy", 5.0, 0.35)
	tw.tween_property(burst, "light_energy", 0.0, 1.2)
	tw.tween_callback(burst.queue_free)
	var u: BaseUnit = member_sprites.get(unit_id)
	if u and not success:
		u.play_state(BaseUnit.AnimState.HIT)


# --- Props (low-poly placeholders) ---

func _build_props() -> void:
	_mesh(_plane(Vector2(34, 34)), Color(0.4, 0.44, 0.28), Vector3.ZERO)
	_mesh(_cyl(5.2, 5.2, 0.02), Color(0.5, 0.4, 0.27), Vector3(0, 0.01, 0))
	_build_fire()
	_build_meditation_ground()
	_build_tent(Vector3(-6.0, 0, -3.0), 25.0, Color(0.6, 0.25, 0.18))
	_build_tent(Vector3(-6.5, 0, 3.2), -15.0, Color(0.55, 0.5, 0.35))
	for i in 14:
		var a := TAU * float(i) / 14.0 + 0.2
		var r := 12.0 + float(i % 3)
		_build_tree(Vector3(cos(a) * r, 0, sin(a) * r), 0.8 + float(i % 4) * 0.15)
	selection_ring = _mesh(_torus(0.45, 0.62), Color(0.95, 0.75, 0.2), Vector3.ZERO, true)
	selection_ring.visible = false


func _build_fire() -> void:
	for i in 10:
		var a := TAU * float(i) / 10.0
		var stone := _mesh(_sphere(0.22), Color(0.45, 0.44, 0.42), Vector3(cos(a) * 0.85, 0.1, sin(a) * 0.85))
		stone.scale = Vector3(1.0, 0.6, 1.0)
	for i in 3:
		var log_mesh := _mesh(_cyl(0.1, 0.1, 1.4), Color(0.35, 0.22, 0.12), Vector3(0, 0.15, 0))
		log_mesh.rotation = Vector3(deg_to_rad(80), deg_to_rad(60.0 * i), 0)
	var flame_specs := [[0.35, 0.9, Color(0.95, 0.35, 0.08)], [0.25, 1.25, Color(1.0, 0.6, 0.12)], [0.16, 0.75, Color(1.0, 0.9, 0.4)]]
	for spec: Array in flame_specs:
		var fl := _mesh(_cone(float(spec[0]), float(spec[1])), spec[2], Vector3(0, 0.2 + float(spec[1]) * 0.5, 0), true)
		flames.append(fl)
	fire_light = OmniLight3D.new()
	fire_light.name = "FireLight"
	fire_light.light_color = Color(1.0, 0.6, 0.3)
	fire_light.light_energy = 2.6
	fire_light.omni_range = _fire_range
	props.add_child(fire_light)
	fire_light.position = Vector3(0, 1.1, 0)
	# Cooking tripod and pot.
	var pot_pos := Vector3(1.5, 0, 1.0)
	_mesh(_cyl(0.3, 0.22, 0.36), Color(0.15, 0.14, 0.13), pot_pos + Vector3(0, 0.45, 0))
	for i in 3:
		var a := TAU * float(i) / 3.0
		var leg := _mesh(_cyl(0.03, 0.03, 1.3), Color(0.3, 0.2, 0.1), pot_pos + Vector3(cos(a) * 0.35, 0.6, sin(a) * 0.35))
		leg.rotation = Vector3(sin(a) * 0.3, 0, -cos(a) * 0.3)


func _build_meditation_ground() -> void:
	var p := meditation_spot
	_mesh(_cyl(1.2, 1.3, 0.2), Color(0.62, 0.6, 0.56), p + Vector3(0, 0.1, 0))
	_mesh(_cyl(0.42, 0.42, 0.1), Color(0.6, 0.15, 0.12), p + Vector3(0, 0.25, 0))
	_mesh(_box(Vector3(0.12, 1.5, 0.12)), Color(0.3, 0.2, 0.1), p + Vector3(1.1, 0.75, 0.4))
	_mesh(_box(Vector3(0.3, 0.35, 0.3)), Color(0.95, 0.7, 0.35), p + Vector3(1.1, 1.6, 0.4), true)
	lantern = OmniLight3D.new()
	lantern.name = "Lantern"
	lantern.light_color = Color(1.0, 0.78, 0.45)
	lantern.light_energy = 1.6
	lantern.omni_range = 5.0
	props.add_child(lantern)
	lantern.position = p + Vector3(1.1, 1.6, 0.4)
	var sign_label := Label3D.new()
	sign_label.text = "ลานนั่งสมาธิ"
	sign_label.font_size = 48
	sign_label.pixel_size = 0.006
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_label.modulate = Color(0.98, 0.94, 0.82)
	sign_label.outline_modulate = Color(0.1, 0.08, 0.06)
	sign_label.outline_size = 10
	props.add_child(sign_label)
	sign_label.position = p + Vector3(0, 3.1, 0)


func _build_tent(pos: Vector3, yaw_deg: float, color: Color) -> void:
	var t := _mesh(_prism(Vector3(2.6, 1.7, 3.0)), color, pos + Vector3(0, 0.85, 0))
	t.rotation.y = deg_to_rad(yaw_deg)


func _build_tree(pos: Vector3, s: float) -> void:
	_mesh(_cyl(0.18 * s, 0.24 * s, 1.6 * s), Color(0.35, 0.24, 0.14), pos + Vector3(0, 0.8 * s, 0))
	_mesh(_cone(1.2 * s, 2.6 * s), Color(0.18, 0.36, 0.2), pos + Vector3(0, 2.6 * s, 0))


func _mesh(mesh: Mesh, color: Color, pos: Vector3, glow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	props.add_child(mi)
	mi.position = pos
	return mi


func _plane(size: Vector2) -> PlaneMesh:
	var m := PlaneMesh.new()
	m.size = size
	return m


func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 12
	return m


func _cone(r: float, h: float) -> CylinderMesh:
	return _cyl(0.0, r, h)


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 10
	m.rings = 6
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _prism(size: Vector3) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = size
	return m


func _torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 24
	m.ring_segments = 6
	return m
