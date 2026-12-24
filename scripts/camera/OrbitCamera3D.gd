extends Node3D
## Battle camera rig: this node (pivot, yaw) -> Tilt (pitch) -> Camera3D (orthographic).
## Orbits 360 degrees, tilts, pans, zooms, and fades scenery that hides a unit.
##   Mouse: right-drag orbit/tilt, middle-drag pan, wheel zoom.  Keys: WASD/arrows pan, Z/C turn 45 degrees.
##   Touch: one finger orbit/tilt, two fingers pan and pinch zoom.

const SceneryFader := preload("res://scripts/camera/SceneryFader.gd")
const UNIT_GROUP := &"units"
const MAX_OCCLUDERS_PER_RAY := 8

@export_group("Orbit")
@export var start_yaw_degrees: float = 45.0
@export var start_tilt_degrees: float = 40.0
@export var min_tilt_degrees: float = 25.0
@export var max_tilt_degrees: float = 60.0
@export var orbit_degrees_per_pixel: float = 0.3
@export var smoothing: float = 12.0

@export_group("Zoom")
## Visible world height in tiles. Smaller = closer. The sprite sharpness cap can raise the minimum.
@export var start_view_height: float = 12.0
@export var min_view_height: float = 7.0
@export var max_view_height: float = 24.0
@export var zoom_step: float = 1.1

@export_group("Pan")
@export var pan_speed: float = 0.8  # screen heights per second
@export var pan_bounds: Rect2 = Rect2(-20, -20, 40, 40)  # world x / z

@export_group("Occlusion")
@export_flags_3d_physics var occluder_mask: int = 2
@export_range(0.0, 1.0) var faded_opacity: float = 0.3
@export var fade_speed: float = 6.0

var target_yaw: float = 0.0  # radians, unwrapped so turning never spins the long way round
var target_tilt: float = 0.0
var target_view_height: float = 0.0
var target_position: Vector3 = Vector3.ZERO

var _yaw: float = 0.0  # live value kept here because rotation.y wraps at 180 degrees
var _faders: Dictionary = {}  # MeshInstance3D -> SceneryFader, while not fully solid
var _hiding: Dictionary = {}  # MeshInstance3D -> true, meshes hiding a unit right now
var _touches: Dictionary = {}  # finger index -> Vector2

@onready var _tilt: Node3D = $Tilt
@onready var _camera: Camera3D = $Tilt/Camera3D
@onready var _ray: RayCast3D = $OcclusionRay


func _ready() -> void:
	target_yaw = deg_to_rad(start_yaw_degrees)
	target_tilt = deg_to_rad(start_tilt_degrees)
	target_view_height = start_view_height
	target_position = global_position
	_ray.collision_mask = occluder_mask
	snap()


# --- Public controls ---

func orbit(yaw_degrees: float, tilt_degrees: float = 0.0) -> void:
	target_yaw += deg_to_rad(yaw_degrees)
	target_tilt = clampf(target_tilt + deg_to_rad(tilt_degrees), deg_to_rad(min_tilt_degrees), deg_to_rad(max_tilt_degrees))


## Turns to the next 45-degree stop, where grid facings line up with the drawn directions.
func turn_step(steps: int) -> void:
	target_yaw = snappedf(target_yaw, PI / 4.0) + steps * PI / 4.0


## factor > 1 zooms in, < 1 zooms out.
func zoom_by(factor: float) -> void:
	target_view_height = _clamp_view_height(target_view_height / maxf(factor, 0.01))


func focus_on(world_point: Vector3) -> void:
	target_position = _clamp_to_bounds(Vector3(world_point.x, global_position.y, world_point.z))


## Moves the view by a distance in screen pixels (content follows the drag).
func pan_pixels(screen_delta: Vector2) -> void:
	var units_per_pixel := _camera.size / maxf(_event_view_height(), 1.0)
	var right := Vector3(cos(target_yaw), 0.0, -sin(target_yaw))
	var toward_viewer := Vector3(sin(target_yaw), 0.0, cos(target_yaw))
	var move := right * -screen_delta.x + toward_viewer * (-screen_delta.y / sin(target_tilt))
	target_position = _clamp_to_bounds(target_position + move * units_per_pixel)


## Jumps to the targets without smoothing.
func snap() -> void:
	target_view_height = _clamp_view_height(target_view_height)
	_apply(1.0)


func get_camera() -> Camera3D:
	return _camera


## Closest allowed zoom (view height in tiles) that keeps every sprite within
## sprite_spec.max_screen_scale of its native size, counted in real device pixels.
func get_sharpness_limit(screen_height_px: float) -> float:
	var dm := get_tree().root.get_node_or_null("DataManager")
	var spec: Dictionary = dm.get_sprite_spec() if dm != null else {}
	if spec.is_empty():
		return min_view_height
	var largest := 1.0
	for unit: Node in get_tree().get_nodes_in_group(UNIT_GROUP):
		largest = maxf(largest, unit.get_unit_scale())
	return screen_height_px * largest / (float(spec["tile_width_px"]) * float(spec["max_screen_scale"]))


# --- Frame updates ---

func _process(delta: float) -> void:
	var keys := Vector2(
		float(_key(KEY_D) or _key(KEY_RIGHT)) - float(_key(KEY_A) or _key(KEY_LEFT)),
		float(_key(KEY_S) or _key(KEY_DOWN)) - float(_key(KEY_W) or _key(KEY_UP)))
	if keys != Vector2.ZERO:
		pan_pixels(-keys.normalized() * pan_speed * _event_view_height() * delta)
	# Re-clamped every frame: the window can be resized and bigger units can appear.
	target_view_height = _clamp_view_height(target_view_height)
	_apply(1.0 - exp(-smoothing * delta))
	_update_fades(delta)


func _physics_process(_delta: float) -> void:
	_find_occluders()


func _apply(weight: float) -> void:
	_yaw = lerpf(_yaw, target_yaw, weight)
	rotation.y = _yaw
	_tilt.rotation.x = lerpf(_tilt.rotation.x, -target_tilt, weight)
	global_position = global_position.lerp(target_position, weight)
	# The cap is applied to the live value too, so easing never passes it.
	_camera.size = maxf(lerpf(_camera.size, target_view_height, weight), get_sharpness_limit(_device_view_height()))


func _clamp_view_height(value: float) -> float:
	var closest := maxf(min_view_height, get_sharpness_limit(_device_view_height()))
	return clampf(value, closest, maxf(max_view_height, closest))


func _clamp_to_bounds(point: Vector3) -> Vector3:
	return Vector3(
		clampf(point.x, pan_bounds.position.x, pan_bounds.end.x), point.y,
		clampf(point.z, pan_bounds.position.y, pan_bounds.end.y))


# 3D is rendered at the window's real pixel size, whatever the 2D stretch scale is.
func _device_view_height() -> float:
	return float(get_window().size.y)


# Input events arrive in stretched (canvas) coordinates.
func _event_view_height() -> float:
	return get_viewport().get_visible_rect().size.y


func _key(code: Key) -> bool:
	return Input.is_physical_key_pressed(code)


# --- Input (unhandled, so the HUD always wins) ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_drag_orbit(motion.relative)
		elif motion.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			pan_pixels(motion.relative)
	elif event is InputEventMouseButton and event.is_pressed():
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom_by(zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_by(1.0 / zoom_step)
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		match (event as InputEventKey).physical_keycode:
			KEY_Z:
				turn_step(-1)
			KEY_C:
				turn_step(1)
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
		else:
			_touches.erase(touch.index)
	elif event is InputEventScreenDrag:
		_on_screen_drag(event as InputEventScreenDrag)


func _on_screen_drag(drag: InputEventScreenDrag) -> void:
	if _touches.size() < 2 or not _touches.has(drag.index):
		_touches[drag.index] = drag.position
		_drag_orbit(drag.relative)
		return
	var other := Vector2.ZERO
	for index: int in _touches:
		if index != drag.index:
			other = _touches[index]
			break
	var before := (_touches[drag.index] as Vector2).distance_to(other)
	_touches[drag.index] = drag.position
	if before > 1.0:
		zoom_by(drag.position.distance_to(other) / before)
	pan_pixels(drag.relative * 0.5)  # each finger moves the midpoint by half


func _drag_orbit(relative: Vector2) -> void:
	orbit(-relative.x * orbit_degrees_per_pixel, relative.y * orbit_degrees_per_pixel)


# --- Occlusion ---

func _find_occluders() -> void:
	_hiding.clear()
	var to_camera := _camera.global_basis.z
	for unit: Node in get_tree().get_nodes_in_group(UNIT_GROUP):
		for point: Vector3 in unit.get_occlusion_points(_camera.global_basis):
			_cast_from(point, to_camera)


func _cast_from(origin: Vector3, to_camera: Vector3) -> void:
	_ray.global_position = origin
	_ray.target_position = to_camera * _camera.position.z * 2.0
	_ray.clear_exceptions()
	for i: int in MAX_OCCLUDERS_PER_RAY:
		_ray.force_raycast_update()
		if not _ray.is_colliding():
			return
		var collider := _ray.get_collider() as CollisionObject3D
		if collider == null:
			return
		for mesh: MeshInstance3D in _meshes_of(collider):
			_hiding[mesh] = true
		_ray.add_exception(collider)


## A collider hides its parent mesh (Godot's "create collision" layout) or, failing that, its child meshes.
func _meshes_of(collider: CollisionObject3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if collider.get_parent() is MeshInstance3D:
		out.append(collider.get_parent())
		return out
	out.assign(collider.find_children("*", "MeshInstance3D", true, false))
	return out


func _update_fades(delta: float) -> void:
	for mesh: Variant in _hiding:
		if is_instance_valid(mesh) and not _faders.has(mesh):
			_faders[mesh] = SceneryFader.new(mesh)
	for mesh: Variant in _faders.keys():
		if not is_instance_valid(mesh):
			_faders.erase(mesh)
			continue
		var fader: SceneryFader = _faders[mesh]
		var goal := faded_opacity if _hiding.has(mesh) else 1.0
		fader.set_opacity(move_toward(fader.opacity, goal, fade_speed * delta))
		if fader.opacity >= 1.0:
			_faders.erase(mesh)


func _exit_tree() -> void:
	for fader: SceneryFader in _faders.values():
		fader.restore()
	_faders.clear()
