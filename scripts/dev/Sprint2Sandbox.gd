extends Node3D
## Development scene for Sprint 2: try the orbit camera, BaseUnit facing/animation and scenery fading.
## Replace as main scene once BattleScene exists.

const UnitScene := preload("res://scenes/units/BaseUnit.tscn")
const ANIMATION_KEYS: Array[String] = ["idle", "walk", "attack", "guard", "hit", "knockdown", "defeat", "cast"]
const HELP := "ลากเมาส์ขวา: หมุน/ก้มเงย   ล้อเมาส์: ซูม   ลากปุ่มกลางหรือ WASD: เลื่อน   Z / C: หมุนทีละ 45°\nคลิกซ้าย: ให้มู่เฉินเดิน   ปุ่ม 1-8: เล่นท่า   มือถือ: 1 นิ้วหมุน, 2 นิ้วเลื่อนและซูม"

var _hero: Node3D
var _units: Array[Node3D] = []

@onready var _rig: Node3D = $OrbitCamera3D
@onready var _info: Label = $UI/Info


func _ready() -> void:
	_build_ground()
	_box(Vector3(3.0, 2.2, 0.3), Vector3(2.5, 1.1, 2.5), Color("#B7A78C"))  # wall
	_box(Vector3(3.6, 0.25, 2.6), Vector3(-3.5, 2.4, 0.5), Color("#4E5661"))  # inn roof
	for corner: Vector2 in [Vector2(-5.1, -0.6), Vector2(-1.9, -0.6), Vector2(-5.1, 1.6), Vector2(-1.9, 1.6)]:
		_box(Vector3(0.15, 2.3, 0.15), Vector3(corner.x, 1.15, corner.y), Color("#7A4A32"))
	for i: int in 7:
		_box(Vector3(0.14, 3.2, 0.14), Vector3(-1.0 + i * 0.45, 1.6, 4.5 + (i % 2) * 0.3), Color("#6E8F4A"))  # bamboo

	_hero = _spawn("mu_chen", "ally", Vector3(0.5, 0, 0.5), Vector3.BACK)
	_spawn("da_niu", "ally", Vector3(-1.5, 0, 2.5), Vector3.RIGHT)
	_spawn("a_lan", "ally", Vector3(-3.5, 0, 0.5), Vector3.RIGHT)
	_spawn("wolf_fang_chief", "enemy", Vector3(2.5, 0, -1.5), Vector3.LEFT)
	_spawn("wolf_fang_bandit_a", "enemy", Vector3(2.5, 0, 1.5), Vector3.FORWARD)
	_hero.move_finished.connect(func() -> void: _hero.play("idle"))


func _process(_delta: float) -> void:
	var camera: Camera3D = _rig.get_camera()
	var spec: Dictionary = DataManager.get_sprite_spec()
	var ratio := get_window().size.y / camera.size / float(spec["tile_width_px"])
	_info.text = "%s\n\nทิศ %s   ท่า %s   ภาพขยาย %.2f เท่า (สูงสุด %.1f)   %d FPS" % [
		HELP, _hero.direction, _hero.current_animation, ratio, spec["max_screen_scale"], Engine.get_frames_per_second()]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_pressed() and event.button_index == MOUSE_BUTTON_LEFT:
		var camera: Camera3D = _rig.get_camera()
		var hit: Variant = Plane.PLANE_XZ.intersects_ray(camera.project_ray_origin(event.position), camera.project_ray_normal(event.position))
		if hit != null:
			var tile := Vector3(floorf(hit.x) + 0.5, 0.0, floorf(hit.z) + 0.5)
			var path: Array[Vector3] = [Vector3(tile.x, 0.0, _hero.position.z), tile]
			_hero.move_along(path)
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		var index: int = event.physical_keycode - KEY_1
		if index >= 0 and index < ANIMATION_KEYS.size():
			for unit: Node3D in _units:
				unit.play(ANIMATION_KEYS[index], true)


func _spawn(preset: String, team: String, at: Vector3, facing: Vector3) -> Node3D:
	var unit: Node3D = UnitScene.instantiate()
	unit.preset_id = preset
	unit.team = team
	unit.position = at
	add_child(unit)
	unit.set_facing(facing)
	_units.append(unit)
	return unit


func _build_ground() -> void:
	var image := Image.create(2, 2, false, Image.FORMAT_RGB8)
	image.fill(Color("#93A46F"))
	image.set_pixel(0, 0, Color("#8B9C68"))
	image.set_pixel(1, 1, Color("#8B9C68"))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.uv1_scale = Vector3(10, 10, 1)
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	plane.material = mat
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	add_child(ground)


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	add_child(node)
	var body := StaticBody3D.new()
	body.collision_layer = 2  # occluder
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	node.add_child(body)
