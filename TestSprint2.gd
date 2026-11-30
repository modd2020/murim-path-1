extends SceneTree
## Sprint 2 verification: loads TestBattle25D.tscn and checks grid math, pathfinding,
## 8-way facing, unit movement and camera occlusion fading.
## Run: godot --headless --path . --script res://TestSprint2.gd   (exit code 0 = pass, 1 = fail)

const SCENE := "res://scenes/battle/TestBattle25D.tscn"

var _passed: int = 0
var _failed: int = 0
var _moves: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_passed += 1
		print("  [PASS] ", label)
	else:
		_failed += 1
		printerr("  [FAIL] ", label, ("  -> " + detail) if detail != "" else "")


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, label, "expected %s, got %s" % [expected, actual])


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _run() -> void:
	var scene: Node3D = (load(SCENE) as PackedScene).instantiate()
	root.add_child(scene)
	await _frames(3)

	var grid: BattleGrid = scene.get_node("BattleGrid")
	var cam: OrbitCamera3D = scene.get_node("OrbitCamera3D")
	var player: BaseUnit = scene.get_node("Units/Player")
	var enemy: BaseUnit = scene.get_node("Units/Enemy")

	print("\n-- BattleGrid --")
	_eq(grid.grid_size, Vector2i(15, 15), "default grid 15x15")
	_eq(grid.get_node("GridOverlay").multimesh.instance_count, 225, "MultiMesh has 225 tile instances")
	var roundtrip_ok := true
	for y in grid.grid_size.y:
		for x in grid.grid_size.x:
			var c := Vector2i(x, y)
			if grid.world_to_grid(grid.grid_to_world(c)) != c:
				roundtrip_ok = false
	_check(roundtrip_ok, "grid_to_world / world_to_grid round-trip for all cells")
	_eq(grid.grid_to_world(Vector2i(7, 7)), Vector3.ZERO, "center cell (7,7) at world origin")
	_eq(grid.world_to_grid(Vector3(0.74, 0, -0.74)), Vector2i(7, 7), "world point inside center tile")
	_check(not grid.is_in_bounds(grid.world_to_grid(Vector3(20, 0, 0))), "off-grid point is out of bounds")

	for c: Vector2i in [Vector2i(5, 9), Vector2i(9, 9), Vector2i(3, 4), Vector2i(11, 8), Vector2i(11, 9), Vector2i(11, 10),
			Vector2i(6, 5), Vector2i(8, 5), Vector2i(6, 7), Vector2i(8, 7)]:
		_check(grid.is_cell_blocked(c), "obstacle blocks %s" % c)
	_check(not grid.is_cell_blocked(Vector2i(7, 6)), "cell under pavilion roof stays walkable")

	_eq(grid.get_distance(Vector2i(0, 0), Vector2i(3, 4)), 7, "Manhattan distance")
	var p := grid.find_path(Vector2i(0, 0), Vector2i(0, 5))
	_eq(p.size(), 6, "straight path length")
	var detour := grid.find_path(Vector2i(4, 9), Vector2i(6, 9))  # crate at (5,9)
	_check(detour.size() > 3 and not detour.has(Vector2i(5, 9)), "path detours around crate", str(detour))
	_check(grid.find_path(player.cell, enemy.cell).is_empty(), "cannot path into an occupied cell")
	var reach := grid.get_reachable_cells(player.cell, 4)
	_check(not reach.has(player.cell) and reach.size() > 0, "reachable cells exclude start")
	_check(reach.all(func(c: Vector2i) -> bool: return grid.get_distance(player.cell, c) <= 4), "reachable within move range")

	grid.set_hover(Vector2i(0, 0))
	_eq(grid.get_cell_color(Vector2i(0, 0)), grid.color_hover, "hover highlight color")
	var cam3d := cam.get_camera()
	var center_screen := cam3d.unproject_position(grid.grid_to_world(player.cell))
	_eq(grid.screen_to_cell(cam3d, center_screen), player.cell, "screen_to_cell picks the unit's tile")

	print("\n-- 8-way facing --")
	var fwd := Vector3.FORWARD  # camera looking -Z
	var right := Vector3.RIGHT
	_eq(BaseUnit.compute_dir_index(Vector3.BACK, fwd, right), 0, "facing camera -> 0 (S)")
	_eq(BaseUnit.compute_dir_index(Vector3.LEFT, fwd, right), 2, "facing screen-left -> 2 (W)")
	_eq(BaseUnit.compute_dir_index(Vector3.FORWARD, fwd, right), 4, "facing away -> 4 (N)")
	_eq(BaseUnit.compute_dir_index(Vector3(1, 0, -1).normalized(), fwd, right), 5, "away-right -> 5 (NE)")
	_eq(BaseUnit.compute_dir_index(Vector3.RIGHT, fwd, right), 6, "facing screen-right -> 6 (E)")
	_eq(BaseUnit.compute_dir_index(Vector3(1, 0, 1).normalized(), fwd, right), 7, "toward-right -> 7 (SE)")

	var cf := cam.get_camera_forward_xz()
	var idx_before := player.update_facing_8way(cf, cam)
	_eq(idx_before, 4, "unit facing along camera forward shows back (N)")
	_check(not player.sprite.flip_h and player.sprite.frame_coords.y == 4, "N uses row 4, no flip")
	player.update_facing_8way(-cam.get_camera_right_xz(), cam)
	_check(player.dir_index == 2 and player.sprite.flip_h and player.sprite.frame_coords.y == 2, "W mirrors E row via flip_h")
	cam.rotate_by(180.0, 0.0)
	await _frames(90)
	_check(absf(cam.get_camera_forward_xz().dot(cf) + 1.0) < 0.05, "camera orbited 180°")
	_eq(player.update_facing_8way(cf, cam), 0, "same world facing after 180° orbit shows front (S)")

	print("\n-- Movement --")
	var bus := root.get_node("/root/EventBus")
	bus.unit_moved.connect(func(id: String, a: Vector2i, b: Vector2i) -> void: _moves.append([id, a, b]))
	var start := player.cell
	var target := start + Vector2i(-2, -1)
	var path := grid.find_path(start, target)
	_check(not scene.request_move(Vector2i(0, 0)), "far cell rejected (outside move range)")
	_check(not scene.request_move(Vector2i(5, 9)), "obstacle cell rejected")
	_check(scene.request_move(target), "request_move to reachable cell accepted")
	await player.movement_finished
	_eq(player.cell, target, "player arrived at target cell")
	_check(player.global_position.is_equal_approx(grid.grid_to_world(target)), "player world position matches cell")
	_check(grid.get_occupant(target) == player and grid.get_occupant(start) == null, "occupancy updated")
	_eq(_moves.size(), path.size() - 1, "EventBus.unit_moved emitted once per step")
	_eq(player.state, BaseUnit.AnimState.IDLE, "back to IDLE after walking")

	print("\n-- Stats & states --")
	_eq(player.max_hp, 110, "player Max HP from UnitStats (novice)")
	_eq(player.max_qi, 30, "player Max Qi capped by novice override")
	_eq(enemy.max_hp, 50 + 8 * 10 + 8 * 2, "enemy Max HP includes sabre_1 class bonus")
	enemy.play_state(BaseUnit.AnimState.KNOCKDOWN)
	_eq(enemy.state, BaseUnit.AnimState.KNOCKDOWN, "knockdown state")
	enemy.play_state(BaseUnit.AnimState.ATTACK)
	await _frames(40)
	_eq(enemy.state, BaseUnit.AnimState.IDLE, "attack returns to idle")
	enemy.apply_hp_delta(-9999)
	_eq(enemy.state, BaseUnit.AnimState.DEFEATED, "0 HP -> defeated")

	print("\n-- Occlusion --")
	var pavilion: Node3D = scene.get_node("Obstacles/Pavilion")
	player.place_on_grid(grid, Vector2i(7, 6))  # under the roof
	cam.focus_target(player.global_position, true)
	await _frames(60)
	_check(cam.get_occlusion_alpha(pavilion) < 0.5, "roof fades when blocking the view",
		"alpha=%s" % cam.get_occlusion_alpha(pavilion))
	var roof: MeshInstance3D = pavilion.get_node("Roof")
	var fade_mat := roof.material_override as BaseMaterial3D
	_check(fade_mat != null and fade_mat.albedo_color.a < 0.5
		and fade_mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, "roof uses alpha-blended fade material")
	player.place_on_grid(grid, Vector2i(1, 13))
	cam.focus_target(player.global_position, true)
	await _frames(90)
	_check(roof.material_override == null, "roof original material restored when out of line of sight")

	print("\n==== Sprint 2: %d passed, %d failed ====" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
