extends Node3D
## One character on the battlefield: body + head sprites, 8-way facing, animation and walking.
## Visual only. Stats live in UnitStats; this node reacts to EventBus and never changes them.

signal animation_finished(anim_id: String)
signal move_finished

const SpriteAtlas := preload("res://scripts/units/SpriteAtlas.gd")
const GROUP := &"units"
const HEAD_SORT_OFFSET := 0.05  # draws the head just after its own body, never over a nearer unit

@export var unit_id: String = ""
@export var preset_id: String = ""
@export_enum("ally", "enemy", "neutral") var team: String = "ally"
@export var move_speed: float = 3.0  # tiles per second

var facing: Vector3 = Vector3.BACK
var direction: String = "S"
var current_animation: String = ""
var uses_placeholder: bool = false

var _spec: Dictionary = {}
var _animations: Dictionary = {}
var _per_direction: int = 0
var _neck: Array = []
var _unit_scale: float = 1.0
var _frame: int = 0
var _frame_time: float = 0.0
var _finished: bool = false
var _path: Array[Vector3] = []

@onready var _visual: Node3D = $Visual
@onready var _body: Sprite3D = $Visual/Body
@onready var _head: Sprite3D = $Visual/Head
@onready var _ring: MeshInstance3D = $Ring


func _ready() -> void:
	add_to_group(GROUP)
	_connect_bus()
	if preset_id != "":
		setup(preset_id, team)


## Loads art for a preset from appearance.json. Returns false for unknown or portrait-only presets.
func setup(new_preset_id: String, new_team: String = "ally") -> bool:
	var dm := _autoload("DataManager")
	if dm == null:
		return false
	var preset: Dictionary = dm.get_preset_data(new_preset_id)
	if preset.is_empty() or preset.get("body_sheet") == null:
		push_error("BaseUnit: preset '%s' has no battle sprite." % new_preset_id)
		return false
	preset_id = new_preset_id
	if unit_id == "":
		unit_id = new_preset_id
	_spec = dm.get_sprite_spec()
	_animations = SpriteAtlas.build_animations(_spec)
	_per_direction = SpriteAtlas.frames_per_direction(_spec)
	_unit_scale = float(preset.get("scale", 1.0))
	_load_body(dm.get_body_sheet_data(String(preset["body_sheet"])))
	_load_head()
	set_team(new_team)
	play("idle", true)
	return true


func set_team(new_team: String) -> void:
	team = new_team
	var dm := _autoload("DataManager")
	var rings: Dictionary = dm.palettes.get("team_rings", {}) if dm != null else {}
	var mat := _ring.get_active_material(0).duplicate() as StandardMaterial3D
	mat.albedo_color = Color.html(String(rings.get(team, "#FFFFFF")))
	_ring.material_override = mat


func get_unit_scale() -> float:
	return _unit_scale


## Middle of the drawn character in world space (camera focus, effects).
func get_center() -> Vector3:
	return global_position + Vector3.UP * get_height() * 0.5


## Points on the drawn sprite (waist and face) that scenery must not cover.
func get_occlusion_points(camera_basis: Basis) -> Array[Vector3]:
	var drawn_height := get_height() * SpriteAtlas.height_compensation(camera_basis)
	return [global_position + Vector3.UP * drawn_height * 0.5, global_position + Vector3.UP * drawn_height * 0.88]


func get_height() -> float:
	return float(_spec.get("unit_height_px", 0)) / float(_spec.get("tile_width_px", 1)) * _unit_scale


# --- Facing ---

func set_facing(world_direction: Vector3) -> void:
	var flat := Vector3(world_direction.x, 0.0, world_direction.z)
	if not flat.is_zero_approx():
		facing = flat.normalized()
		_refresh_view()


func look_at_point(world_point: Vector3) -> void:
	set_facing(world_point - global_position)


# --- Animation ---

func play(anim_id: String, restart: bool = false) -> void:
	if not _animations.has(anim_id):
		push_warning("BaseUnit: unknown animation '%s'." % anim_id)
		return
	if anim_id == current_animation and not restart and not _finished:
		return
	current_animation = anim_id
	_frame = 0
	_frame_time = 0.0
	_finished = false
	_refresh_view()


## Moves the animation clock. Called by _process; tests call it directly.
func advance(delta: float) -> void:
	if current_animation == "" or _finished:
		return
	var anim: Dictionary = _animations[current_animation]
	var frame_length := 1.0 / float(anim["fps"])
	_frame_time += delta
	while _frame_time >= frame_length:
		_frame_time -= frame_length
		if _frame + 1 < int(anim["frames"]):
			_frame += 1
		elif bool(anim["loop"]):
			_frame = 0
		else:
			_finished = true
			var done := current_animation
			if not bool(anim["hold_last"]):
				play("walk" if is_moving() else "idle", true)
			animation_finished.emit(done)
			return


# --- Movement ---

func is_moving() -> bool:
	return not _path.is_empty()


## Walks through world points in order. Facing follows each step. An empty path finishes at once.
func move_along(points: Array[Vector3]) -> void:
	_path = points.duplicate()
	if _path.is_empty():
		move_finished.emit()
		return
	look_at_point(_path[0])
	play("walk")


func _advance_movement(delta: float) -> void:
	var budget := move_speed * delta
	while budget > 0.0 and is_moving():
		var distance := global_position.distance_to(_path[0])
		if distance > budget:
			global_position = global_position.move_toward(_path[0], budget)
			return
		global_position = _path[0]
		budget -= distance
		_path.remove_at(0)
		if is_moving():
			look_at_point(_path[0])
		else:
			if current_animation == "walk":
				play("idle")
			move_finished.emit()


func _process(delta: float) -> void:
	if _spec.is_empty():
		return
	_advance_movement(delta)
	advance(delta)
	_refresh_view()


# --- Drawing ---

func _refresh_view() -> void:
	if _spec.is_empty() or current_animation == "" or not is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		apply_camera_basis(camera.global_basis)


## Picks the frame, mirroring and stretch for this camera orientation.
func apply_camera_basis(camera_basis: Basis) -> void:
	direction = SpriteAtlas.direction_for(facing, camera_basis)
	var drawn := SpriteAtlas.resolve_drawn(_spec, direction)
	var row := int(drawn["row"])
	var flip := bool(drawn["flip"])
	var index := SpriteAtlas.frame_index(_per_direction, row, int(_animations[current_animation]["start"]), _frame)
	_body.frame = index
	_body.flip_h = flip

	var head_spec: Dictionary = _spec["head_layer"]
	var in_pain := (head_spec.get("pain_animations", []) as Array).has(current_animation)
	_head.frame = row + (_head.hframes if in_pain else 0)
	_head.flip_h = flip
	_head.offset = _head_offset(index, flip)

	_visual.scale = Vector3(1.0, SpriteAtlas.height_compensation(camera_basis), 1.0) * _unit_scale


func _head_offset(index: int, flip: bool) -> Vector2:
	if index >= _neck.size():
		return Vector2.ZERO
	var pivot := _vec2(_spec["pivot_px"])
	var head_spec: Dictionary = _spec["head_layer"]
	var head_pivot := _vec2(head_spec["pivot_px"])
	var head_center := float(head_spec["frame_size_px"]) * 0.5
	var neck := _vec2(_neck[index])
	var x := neck.x - pivot.x - (head_pivot.x - head_center)
	return Vector2(-x if flip else x, pivot.y - neck.y + head_pivot.y - head_center)


func _load_body(sheet: Dictionary) -> void:
	var path := String(sheet.get("texture", ""))
	uses_placeholder = not ResourceLoader.exists(path)
	if uses_placeholder:
		path = String(_spec["placeholder_body"])
	_body.texture = load(path)
	_body.hframes = int(_spec["atlas_columns"])
	_body.vframes = int(_spec["atlas_rows"])
	_body.offset = Vector2(0.0, _vec2(_spec["pivot_px"]).y - float(_spec["frame_size_px"]) * 0.5)
	_configure_sprite(_body)
	# Neck positions per frame sit next to the sheet: <sheet>.json
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".json"))
	_neck = (meta as Dictionary).get("neck", []) if meta is Dictionary else []
	if _neck.size() < _per_direction * (_spec["drawn_directions"] as Array).size():
		push_error("BaseUnit: neck data missing or too short for %s." % path)


# Head sheets are not drawn yet, so every unit uses the placeholder head for now.
func _load_head() -> void:
	var head_spec: Dictionary = _spec["head_layer"]
	_head.texture = load(String(head_spec["placeholder_head"]))
	_head.hframes = (_spec["drawn_directions"] as Array).size()
	_head.vframes = (head_spec["expressions"] as Array).size()
	_configure_sprite(_head)
	_head.sorting_offset = HEAD_SORT_OFFSET


func _configure_sprite(sprite: Sprite3D) -> void:
	sprite.pixel_size = 1.0 / float(_spec["tile_width_px"])
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.shaded = false
	sprite.sorting_use_aabb_center = false


func _vec2(value: Variant) -> Vector2:
	return Vector2(float(value[0]), float(value[1]))


# --- EventBus ---

func _connect_bus() -> void:
	var bus := _autoload("EventBus")
	if bus == null:
		return
	bus.unit_hp_changed.connect(_on_unit_hp_changed)
	bus.unit_died.connect(_on_unit_died)


func _on_unit_hp_changed(changed_id: String, current_hp: int, _max_hp: int, delta: int) -> void:
	if changed_id == unit_id and delta < 0 and current_hp > 0:
		play("hit", true)


func _on_unit_died(dead_id: String) -> void:
	if dead_id == unit_id:
		_path.clear()
		play("defeat", true)


# Looked up at runtime so the scene also loads in headless tests.
func _autoload(node_name: String) -> Node:
	return get_tree().root.get_node_or_null(node_name) if is_inside_tree() else null
