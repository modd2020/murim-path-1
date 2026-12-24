extends SceneTree
## Sprint 2 verification: sprite atlas maths, BaseUnit and OrbitCamera3D.
## Run: godot --headless --path . --script res://TestSprint2.gd   (exit code 0 = pass, 1 = fail)

const SpriteAtlas := preload("res://scripts/units/SpriteAtlas.gd")

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var dm := root.get_node_or_null("DataManager")
	_check(dm != null and dm.is_loaded, "DataManager autoload is ready")
	_test_atlas(dm.get_sprite_spec())
	await _test_unit(dm)
	await _test_camera(dm)
	await _test_occlusion()
	print("\n==== Sprint 2: %d passed, %d failed ====" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("  [PASS] ", label)
	else:
		_failed += 1
		printerr("  [FAIL] ", label, ("  -> " + detail) if detail != "" else "")


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, label, "expected %s, got %s" % [expected, actual])


func _near(actual: float, expected: float, label: String, tolerance: float = 0.01) -> void:
	_check(absf(actual - expected) <= tolerance, label, "expected %f, got %f" % [expected, actual])


func _camera_basis(yaw_deg: float, tilt_deg: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(-tilt_deg))


func _test_atlas(spec: Dictionary) -> void:
	print("\n-- SpriteAtlas --")
	var front := _camera_basis(0, 40)
	_eq(SpriteAtlas.direction_for(Vector3.BACK, front), "S", "facing the camera -> S")
	_eq(SpriteAtlas.direction_for(Vector3.RIGHT, front), "E", "facing screen right -> E")
	_eq(SpriteAtlas.direction_for(Vector3.FORWARD, front), "N", "facing away -> N")
	_eq(SpriteAtlas.direction_for(Vector3.LEFT, front), "W", "facing screen left -> W")
	_eq(SpriteAtlas.direction_for(Vector3(1, 0, 1), front), "SE", "lower right -> SE")
	# A full orbit shows all 8 directions, and tilt never changes the result.
	var seen: Dictionary = {}
	for step: int in 8:
		var low := SpriteAtlas.direction_for(Vector3.BACK, _camera_basis(step * 45.0, 25))
		var high := SpriteAtlas.direction_for(Vector3.BACK, _camera_basis(step * 45.0, 60))
		_eq(low, high, "direction at yaw %d ignores tilt" % (step * 45))
		seen[low] = true
	_eq(seen.size(), 8, "full orbit shows 8 directions")
	_eq(SpriteAtlas.resolve_drawn(spec, "W"), {"row": 2, "flip": true}, "W mirrors E")
	_eq(SpriteAtlas.resolve_drawn(spec, "NE"), {"row": 3, "flip": false}, "NE is drawn")
	var anims := SpriteAtlas.build_animations(spec)
	_eq(int(anims["walk"]["start"]), 4, "walk starts after idle")
	var last := SpriteAtlas.frame_index(31, 4, int(anims["cast"]["start"]), int(anims["cast"]["frames"]) - 1)
	_eq(last, 154, "last frame of the sheet is 154")
	_check(last < int(spec["atlas_columns"]) * int(spec["atlas_rows"]), "atlas grid holds every frame")
	_near(SpriteAtlas.height_compensation(_camera_basis(30, 60)), 2.0, "60 degree tilt doubles sprite height")


func _spawn(preset: String) -> Node3D:
	var unit: Node3D = (load("res://scenes/units/BaseUnit.tscn") as PackedScene).instantiate()
	unit.preset_id = preset
	root.add_child(unit)
	unit.set_process(false)  # tests drive the clock
	return unit


func _test_unit(dm: Node) -> void:
	print("\n-- BaseUnit --")
	for preset: Dictionary in dm.presets_by_id.values():
		if preset.get("portrait_only", false):
			continue
		var each := _spawn(String(preset["id"]))
		_eq(each.current_animation, "idle", "%s spawns in idle" % preset["id"])
		each.free()

	var unit := _spawn("mu_chen")
	var body: Sprite3D = unit.get_node("Visual/Body")
	var head: Sprite3D = unit.get_node("Visual/Head")
	var spec: Dictionary = dm.get_sprite_spec()
	_eq(body.texture.get_width(), int(spec["atlas_columns"]) * int(spec["frame_size_px"]), "body sheet width matches spec")
	_eq(body.texture.get_height(), int(spec["atlas_rows"]) * int(spec["frame_size_px"]), "body sheet height matches spec")
	_check(body.texture.get_image().has_mipmaps(), "body sheet has mipmaps")
	_eq(body.texture_filter, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "linear + mipmap filter")
	_near(unit.get_height(), 207.0 / 144.0, "unit is about 1.44 tiles tall")

	unit.set_facing(Vector3.RIGHT)
	unit.apply_camera_basis(_camera_basis(0, 40))
	_eq(body.frame, 62, "facing right uses the E row")
	var right_x := head.offset.x
	unit.set_facing(Vector3.LEFT)
	unit.apply_camera_basis(_camera_basis(0, 40))
	_check(body.flip_h and head.flip_h, "facing left mirrors body and head")
	_near(head.offset.x, -right_x, "head offset mirrors too")
	_eq(head.frame, 2, "normal expression")

	var finished: Array[String] = []
	unit.animation_finished.connect(func(id: String) -> void: finished.append(id))
	unit.play("attack")
	unit.advance(5.0 / 12.0 + 0.001)
	_eq(finished, ["attack"] as Array[String], "attack finishes once")
	_eq(unit.current_animation, "idle", "attack returns to idle")
	unit.play("knockdown")
	unit.advance(3.0)
	_eq(unit.current_animation, "knockdown", "knockdown holds its last frame")

	var bus := root.get_node("EventBus")
	bus.unit_hp_changed.emit("someone_else", 5, 10, -5)
	_eq(unit.current_animation, "knockdown", "ignores other units' damage")
	bus.unit_hp_changed.emit("mu_chen", 5, 10, -5)
	unit.apply_camera_basis(_camera_basis(0, 40))
	_eq(unit.current_animation, "hit", "damage plays hit")
	_eq(head.frame, 7, "hit uses the pain expression")

	var arrived: Array[bool] = []
	unit.move_finished.connect(func() -> void: arrived.append(true))
	var path: Array[Vector3] = [Vector3(2, 0, 0), Vector3(2, 0, 1)]
	unit.move_along(path)
	unit._process(0.5)
	_near(unit.position.x, 1.5, "walks 3 tiles per second")
	_eq(unit.current_animation, "walk", "plays walk while moving")
	unit._process(0.6)
	_check(unit.position.is_equal_approx(Vector3(2, 0, 1)), "reaches the end of the path", str(unit.position))
	_eq(arrived.size(), 1, "move_finished fires once")
	_eq(unit.current_animation, "idle", "stops in idle")
	_check(unit.facing.is_equal_approx(Vector3.BACK), "keeps the facing of the last step")

	bus.unit_died.emit("mu_chen")
	unit.advance(3.0)
	_eq(unit.current_animation, "defeat", "death holds the defeat pose")
	unit.free()


func _spawn_rig() -> Node3D:
	var rig: Node3D = (load("res://scenes/camera/OrbitCamera3D.tscn") as PackedScene).instantiate()
	root.add_child(rig)
	return rig


func _test_camera(dm: Node) -> void:
	print("\n-- OrbitCamera3D --")
	var rig := _spawn_rig()
	_eq(rig.get_camera().projection, Camera3D.PROJECTION_ORTHOGONAL, "orthographic camera")
	rig.orbit(0, 500)
	_near(rad_to_deg(rig.target_tilt), rig.max_tilt_degrees, "tilt stops at the maximum")
	rig.orbit(0, -500)
	_near(rad_to_deg(rig.target_tilt), rig.min_tilt_degrees, "tilt stops at the minimum")
	rig.orbit(720)
	rig.snap()
	_near(rad_to_deg(rig._yaw), 765.0, "orbits past 360 without unwinding", 0.1)
	rig.orbit(180)
	rig._apply(0.5)
	_near(rad_to_deg(rig._yaw), 855.0, "keeps turning the same way past 180 degrees", 0.1)
	rig.orbit(-180)
	rig.snap()
	rig.orbit(10)
	rig.turn_step(1)
	_near(fposmod(rad_to_deg(rig.target_yaw), 360.0), 90.0, "turn_step lands on a 45 degree stop", 0.1)
	rig.focus_on(Vector3(999, 0, -999))
	_check(rig.target_position.is_equal_approx(Vector3(20, 0, -20)), "focus stays inside the pan bounds")

	var spec: Dictionary = dm.get_sprite_spec()
	for height: float in [720.0, 1080.0, 2160.0]:
		var limit: float = rig.get_sharpness_limit(height)
		_near(height / limit / float(spec["tile_width_px"]), 1.3, "closest zoom at %dpx is 1.3x" % height)
	var normal: float = rig.get_sharpness_limit(1080)
	var chief := _spawn("wolf_fang_chief")
	_near(rig.get_sharpness_limit(1080) / normal, 1.2, "a 1.2x boss moves the limit back")
	chief.free()
	rig.zoom_by(1000)
	rig.snap()
	var closest := maxf(rig.min_view_height, rig.get_sharpness_limit(root.size.y))
	_near(rig.get_camera().size, closest, "zooming in stops at the closest allowed view")
	rig.zoom_by(0.001)
	rig.snap()
	_near(rig.get_camera().size, rig.max_view_height, "zooming out stops at the maximum")

	# Dragging moves the ground with the pointer.
	rig.focus_on(Vector3.ZERO)
	rig.snap()
	var before: Vector2 = rig.get_camera().unproject_position(Vector3.ZERO)
	rig.pan_pixels(Vector2(40, 25))
	rig.snap()
	var moved: Vector2 = rig.get_camera().unproject_position(Vector3.ZERO) - before
	_check(moved.distance_to(Vector2(40, 25)) < 1.0, "pan follows the pointer", str(moved))
	rig.free()
	await process_frame


func _alpha(mesh: MeshInstance3D) -> float:
	var mat := mesh.get_active_material(0) as BaseMaterial3D
	return mat.albedo_color.a if mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA else 1.0


func _test_occlusion() -> void:
	print("\n-- Occlusion --")
	var rig := _spawn_rig()
	var unit := _spawn("mu_chen")
	var toward: Vector3 = rig.get_camera().global_basis.z
	var shared := StandardMaterial3D.new()  # one material on every wall, as in a real map
	var walls: Array[MeshInstance3D] = []
	for at: Vector3 in [unit.get_center() + toward * 3.0, unit.get_center() + toward * 5.0, unit.get_center() - toward * 3.0]:
		var wall := MeshInstance3D.new()
		var body := StaticBody3D.new()
		body.collision_layer = 2
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		body.add_child(shape)
		wall.mesh = BoxMesh.new()
		wall.mesh.surface_set_material(0, shared)
		wall.add_child(body)
		wall.position = at
		root.add_child(wall)
		walls.append(wall)
	for i: int in 3:
		await physics_frame
	rig._update_fades(10.0)
	_near(_alpha(walls[0]), rig.faded_opacity, "wall in front fades")
	_near(_alpha(walls[1]), rig.faded_opacity, "second wall in front fades too")
	_near(_alpha(walls[2]), 1.0, "wall behind stays solid")
	_near(shared.albedo_color.a, 1.0, "the shared material is not touched")
	for i: int in 2:
		walls[i].position += Vector3(0, 0, 100)
	walls[2].position = unit.get_occlusion_points(rig.get_camera().global_basis)[1] + toward * 1.5 + rig.get_camera().global_basis.y * 0.55
	for i: int in 3:
		await physics_frame
	rig._update_fades(10.0)
	_near(_alpha(walls[2]), rig.faded_opacity, "a roof covering only the head fades")
	unit.position = Vector3(50, 0, 50)
	for i: int in 3:
		await physics_frame
	rig._update_fades(10.0)
	_check(walls[0].get_active_material(0) == shared, "wall gets its own material back when nobody is behind it")
	for wall: MeshInstance3D in walls:
		wall.free()
	unit.free()
	rig.free()
