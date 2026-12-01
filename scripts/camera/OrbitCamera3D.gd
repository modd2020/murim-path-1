class_name OrbitCamera3D
extends Node3D
## High-angle isometric orbit camera.
## - Right-mouse drag (or Q/E) orbits 360° around Y; vertical drag adjusts pitch within limits.
## - Mouse wheel zooms between min/max distance.
## - focus_target() smoothly moves the orbit pivot.
## - A RayCast3D from camera to occlusion_target fades nodes in group "occludable" that block the view.
## The node itself is the pivot; its Camera3D child is positioned every frame (no threads, Web-safe).

const OCCLUDABLE_GROUP := &"occludable"

@export_group("Orbit")
@export var yaw_degrees: float = 45.0
@export var pitch_degrees: float = 50.0
@export var min_pitch_degrees: float = 30.0
@export var max_pitch_degrees: float = 75.0
@export var mouse_sensitivity: float = 0.3  ## Degrees per pixel of drag.
@export var key_rotate_speed: float = 120.0  ## Degrees per second for the orbit keys.
@export var rotate_left_key: Key = KEY_Q  ## KEY_NONE disables.
@export var rotate_right_key: Key = KEY_E
@export var rotation_smoothing: float = 12.0

@export_group("Zoom")
@export var distance: float = 18.0
@export var min_distance: float = 8.0
@export var max_distance: float = 32.0
@export var zoom_step: float = 1.12
@export var zoom_smoothing: float = 10.0

@export_group("Focus")
@export var focus_smoothing: float = 6.0

@export_group("Occlusion")
@export var occlusion_enabled: bool = true
@export var occlusion_target: Node3D  ## Usually the active unit. Falls back to the focus point.
@export var target_height_offset: float = 1.0
@export_range(0.0, 1.0) var occluded_alpha: float = 0.25
@export var fade_speed: float = 4.0  ## Alpha units per second.
@export_flags_3d_physics var occlusion_mask: int = 1
@export var max_occluders_per_ray: int = 8

var camera: Camera3D
var _ray: RayCast3D
var _target_yaw: float
var _target_pitch: float
var _target_distance: float
var _target_focus: Vector3
var _rotating: bool = false
var _fades: Dictionary = {}  # occludable root (Node3D) -> current alpha (1 = opaque)
var _fade_mats: Dictionary = {}  # MeshInstance3D -> {"orig": Material, "mat": BaseMaterial3D}


func _ready() -> void:
	camera = get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		add_child(camera)
	camera.top_level = true
	camera.current = true

	_ray = RayCast3D.new()
	_ray.name = "OcclusionRay"
	_ray.top_level = true
	_ray.enabled = false  # driven manually with force_raycast_update()
	_ray.collision_mask = occlusion_mask
	_ray.collide_with_areas = true
	add_child(_ray)

	_target_yaw = yaw_degrees
	_target_pitch = clampf(pitch_degrees, min_pitch_degrees, max_pitch_degrees)
	_target_distance = clampf(distance, min_distance, max_distance)
	_target_focus = global_position
	_apply_camera_transform()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_RIGHT:
				_rotating = mb.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					zoom_by(1.0 / zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					zoom_by(zoom_step)
	elif event is InputEventMouseMotion and _rotating:
		var mm := event as InputEventMouseMotion
		rotate_by(-mm.relative.x * mouse_sensitivity, mm.relative.y * mouse_sensitivity)


func _process(delta: float) -> void:
	var key_dir := 0.0
	if rotate_left_key != KEY_NONE and Input.is_physical_key_pressed(rotate_left_key):
		key_dir += 1.0
	if rotate_right_key != KEY_NONE and Input.is_physical_key_pressed(rotate_right_key):
		key_dir -= 1.0
	if key_dir != 0.0:
		rotate_by(key_dir * key_rotate_speed * delta, 0.0)

	var t_rot := 1.0 - exp(-rotation_smoothing * delta)
	yaw_degrees = lerpf(yaw_degrees, _target_yaw, t_rot)
	pitch_degrees = lerpf(pitch_degrees, _target_pitch, t_rot)
	distance = lerpf(distance, _target_distance, 1.0 - exp(-zoom_smoothing * delta))
	global_position = global_position.lerp(_target_focus, 1.0 - exp(-focus_smoothing * delta))
	_apply_camera_transform()


func _physics_process(delta: float) -> void:
	if occlusion_enabled:
		_update_occlusion(delta)


# --- Public API ---

func rotate_by(yaw_delta_deg: float, pitch_delta_deg: float) -> void:
	_target_yaw += yaw_delta_deg
	_target_pitch = clampf(_target_pitch + pitch_delta_deg, min_pitch_degrees, max_pitch_degrees)


func zoom_by(factor: float) -> void:
	_target_distance = clampf(_target_distance * factor, min_distance, max_distance)


## Smoothly moves the orbit pivot to world_pos (instant = snap).
func focus_target(world_pos: Vector3, instant: bool = false) -> void:
	_target_focus = world_pos
	if instant:
		global_position = world_pos
		_apply_camera_transform()


func get_camera() -> Camera3D:
	return camera


## Camera viewing direction flattened onto the XZ plane (unit length).
func get_camera_forward_xz() -> Vector3:
	var f := -camera.global_basis.z if camera else Vector3.FORWARD
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.0001 else Vector3.FORWARD


## Camera right vector flattened onto the XZ plane (unit length).
func get_camera_right_xz() -> Vector3:
	var r := camera.global_basis.x if camera else Vector3.RIGHT
	r.y = 0.0
	return r.normalized() if r.length_squared() > 0.0001 else Vector3.RIGHT


# --- Internals ---

func _apply_camera_transform() -> void:
	if camera == null:
		return
	var yaw := deg_to_rad(yaw_degrees)
	var pitch := deg_to_rad(pitch_degrees)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.global_position = global_position + offset
	camera.look_at(global_position, Vector3.UP)


func _update_occlusion(delta: float) -> void:
	var blockers: Dictionary = {}
	var to := (occlusion_target.global_position if is_instance_valid(occlusion_target) else global_position) \
		+ Vector3.UP * target_height_offset
	var from := camera.global_position

	_ray.global_transform = Transform3D(Basis.IDENTITY, from)
	_ray.target_position = to - from
	_ray.collision_mask = occlusion_mask
	for i in max_occluders_per_ray:
		_ray.force_raycast_update()
		if not _ray.is_colliding():
			break
		var collider := _ray.get_collider()
		var root := _find_occludable_root(collider as Node)
		if root:
			blockers[root] = true
		if collider is CollisionObject3D:
			_ray.add_exception(collider as CollisionObject3D)
		else:
			break
	_ray.clear_exceptions()

	for root: Node3D in blockers:
		if not _fades.has(root):
			_fades[root] = 1.0

	var step := fade_speed * delta
	for root: Variant in _fades.keys():
		if not is_instance_valid(root):
			_fades.erase(root)
			continue
		var target_alpha := occluded_alpha if blockers.has(root) else 1.0
		var alpha := move_toward(float(_fades[root]), target_alpha, step)
		_apply_alpha(root as Node3D, alpha)
		if alpha >= 1.0 and not blockers.has(root):
			_fades.erase(root)
		else:
			_fades[root] = alpha


func _find_occludable_root(node: Node) -> Node3D:
	while node != null:
		if node.is_in_group(OCCLUDABLE_GROUP) and node is Node3D:
			return node as Node3D
		node = node.get_parent()
	return null


## Fades every MeshInstance3D under root. GeometryInstance3D.transparency is not rendered by the
## Compatibility renderer, so we swap in an alpha-blended copy of the mesh's material while faded
## and restore the original material_override once fully opaque again (keeps the opaque pass cheap).
func _apply_alpha(root: Node3D, alpha: float) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not n is MeshInstance3D:
			continue
		var mi := n as MeshInstance3D
		if alpha >= 0.999:
			if _fade_mats.has(mi):
				mi.material_override = _fade_mats[mi]["orig"]
				_fade_mats.erase(mi)
			continue
		if not _fade_mats.has(mi):
			var base := mi.get_active_material(0) as BaseMaterial3D
			var mat: BaseMaterial3D = base.duplicate() if base else StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			_fade_mats[mi] = {"orig": mi.material_override, "mat": mat}
			mi.material_override = mat
		var fade_mat: BaseMaterial3D = _fade_mats[mi]["mat"]
		fade_mat.albedo_color.a = alpha


## Current fade alpha of an occludable node (1 = fully visible). For debugging/tests.
func get_occlusion_alpha(root: Node3D) -> float:
	return float(_fades.get(root, 1.0))
