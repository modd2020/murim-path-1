extends Node3D
## Sprint 2 sandbox: 15x15 BattleGrid, orbit camera with occlusion fading, and BaseUnits.
## Controls:
##   Left click   — Move mode: walk to a blue cell. Attack mode: attack an enemy on a red cell.
##   A            — toggle Move / Attack mode
##   Right drag   — orbit 360° (vertical drag = pitch);  Q / E — orbit;  Wheel — zoom
##   Space        — re-focus camera on the player
##   H / K / I    — test enemy Hit / Knockdown / Idle animation states

enum Mode { MOVE, ATTACK }

@export var player_start_cell := Vector2i(7, 12)
@export var enemy_start_cell := Vector2i(7, 3)
@export var obstacle_block_height: float = 0.5  ## Obstacles whose bounds cover this height block cells.

@onready var grid: BattleGrid = $BattleGrid
@onready var cam: OrbitCamera3D = $OrbitCamera3D
@onready var player: BaseUnit = $Units/Player
@onready var enemy: BaseUnit = $Units/Enemy
@onready var obstacles: Node3D = $Obstacles
@onready var info_label: Label = $HUD/Info

var mode: Mode = Mode.MOVE
var _reachable: Dictionary = {}
var _attackable: Dictionary = {}


func _ready() -> void:
	_register_obstacles()
	for unit: BaseUnit in [player, enemy]:
		unit.camera_node = cam
	player.place_on_grid(grid, player_start_cell)
	enemy.place_on_grid(grid, enemy_start_cell)
	enemy.face_cell(player.cell, grid)
	player.face_cell(enemy.cell, grid)

	cam.occlusion_target = player
	cam.focus_target(player.global_position, true)
	player.movement_finished.connect(_on_player_movement_finished)
	_refresh_highlights()


func _process(_delta: float) -> void:
	if player.is_moving:
		cam.focus_target(player.global_position)
	_update_info()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_hover((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var c := grid.screen_to_cell(cam.get_camera(), mb.position)
			if mode == Mode.MOVE:
				request_move(c)
			else:
				request_attack(c)
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		match (event as InputEventKey).physical_keycode:
			KEY_A:
				mode = Mode.ATTACK if mode == Mode.MOVE else Mode.MOVE
				_refresh_highlights()
			KEY_SPACE:
				cam.focus_target(player.global_position)
			KEY_H:
				enemy.play_state(BaseUnit.AnimState.HIT)
			KEY_K:
				enemy.play_state(BaseUnit.AnimState.KNOCKDOWN)
			KEY_I:
				enemy.play_state(BaseUnit.AnimState.IDLE)


# --- Actions (also used by the automated test) ---

func request_move(target: Vector2i) -> bool:
	if player.is_moving or not _reachable.has(target):
		return false
	var path := grid.find_path(player.cell, target)
	if path.is_empty():
		return false
	grid.clear_highlights()
	player.move_along_path(path, grid)
	return true


func request_attack(target: Vector2i) -> bool:
	if player.is_moving or not _attackable.has(target):
		return false
	var victim := grid.get_occupant(target) as BaseUnit
	if victim == null or victim.team == player.team:
		return false
	player.play_attack_toward(target, grid)
	victim.face_cell(player.cell, grid)
	victim.play_state(BaseUnit.AnimState.HIT)  # damage resolution arrives in Sprint 3
	return true


# --- Internals ---

## Marks every cell whose center (at obstacle_block_height) lies inside an obstacle's mesh bounds.
## Overhead geometry (e.g. roofs) doesn't block movement.
func _register_obstacles() -> void:
	for obstacle in obstacles.get_children():
		for mesh in obstacle.find_children("*", "MeshInstance3D", true, false):
			var mi := mesh as MeshInstance3D
			var aabb := mi.global_transform * mi.get_aabb()
			for y in grid.grid_size.y:
				for x in grid.grid_size.x:
					var p := grid.grid_to_world(Vector2i(x, y)) + Vector3.UP * obstacle_block_height
					if aabb.has_point(p):
						grid.set_cell_blocked(Vector2i(x, y), true)


func _refresh_highlights() -> void:
	_reachable.clear()
	_attackable.clear()
	var empty: Array[Vector2i] = []
	if mode == Mode.MOVE:
		var cells := grid.get_reachable_cells(player.cell, player.get_move_range())
		for c in cells:
			_reachable[c] = true
		grid.show_targets(empty)
		grid.show_reachable(cells)
	else:
		var rng := _get_attack_range()
		var cells := grid.get_cells_in_range(player.cell, rng.x, rng.y)
		for c in cells:
			_attackable[c] = true
		grid.show_reachable(empty)
		grid.show_targets(cells)
	grid.show_path(empty)


## (min, max) range of the player's first class skill, from skills.json.
func _get_attack_range() -> Vector2i:
	var dm := get_node_or_null("/root/DataManager")
	if dm:
		var skills: Array[Dictionary] = dm.get_skills_for_class(player.class_id)
		for s in skills:
			if int(s.get("range", 0)) > 0:
				return Vector2i(maxi(1, int(s.get("min_range", 1))), int(s["range"]))
	return Vector2i(1, 1)


func _update_hover(screen_pos: Vector2) -> void:
	var c := grid.screen_to_cell(cam.get_camera(), screen_pos)
	grid.set_hover(c)
	if mode == Mode.MOVE and not player.is_moving and _reachable.has(c):
		grid.show_path(grid.find_path(player.cell, c))
	else:
		var empty: Array[Vector2i] = []
		grid.show_path(empty)


func _on_player_movement_finished(_unit: BaseUnit) -> void:
	player.face_cell(enemy.cell, grid)
	_refresh_highlights()


func _update_info() -> void:
	if info_label == null:
		return
	info_label.text = "Mode: %s  [A] toggle   |   Player %s facing %s   |   Hover %s\n" % [
		Mode.keys()[mode], player.cell, BaseUnit.DIR_NAMES[player.dir_index], grid.get_hover()] \
		+ "LMB move/attack · RMB drag / Q E orbit · Wheel zoom · Space focus · H/K/I enemy anim"
