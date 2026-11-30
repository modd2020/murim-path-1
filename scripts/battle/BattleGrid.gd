class_name BattleGrid
extends Node3D
## Tactical grid on the flat plane (y = 0). Pathfinding via AStarGrid2D (4-directional),
## visuals via a single MultiMeshInstance3D (one draw call) with per-cell instance colors.
## Cell (0,0) is the -X/-Z corner; the grid is centered on this node's origin.

signal cell_hovered(cell: Vector2i)

const NO_CELL := Vector2i(-1, -1)
const DIRS_4: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

@export var grid_size: Vector2i = Vector2i(15, 15)
@export var tile_size: float = 1.5
@export_range(0.5, 1.0) var tile_fill: float = 0.92  ## Visual gap between tiles.
@export var show_base_grid: bool = true

@export_group("Colors")
@export var color_base := Color(1, 1, 1, 0.12)
@export var color_blocked := Color(0, 0, 0, 0)
@export var color_reachable := Color(0.25, 0.55, 1.0, 0.45)
@export var color_target := Color(1.0, 0.25, 0.2, 0.5)
@export var color_path := Color(1.0, 0.85, 0.2, 0.65)
@export var color_hover := Color(1, 1, 1, 0.8)

var astar := AStarGrid2D.new()
var _blocked: Dictionary = {}    # Vector2i -> true (static obstacles)
var _occupants: Dictionary = {}  # Vector2i -> Node (units)
var _reachable: Dictionary = {}
var _targets: Dictionary = {}
var _path: Dictionary = {}
var _hover: Vector2i = NO_CELL
var _mmi: MultiMeshInstance3D


func _ready() -> void:
	rebuild()


## (Re)builds pathfinding and visuals. Call again after changing grid_size / tile_size at runtime.
func rebuild() -> void:
	astar.region = Rect2i(Vector2i.ZERO, grid_size)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()
	for cell: Vector2i in _blocked:
		_sync_solid(cell)
	for cell: Vector2i in _occupants:
		_sync_solid(cell)
	_build_multimesh()


func _build_multimesh() -> void:
	if _mmi == null:
		_mmi = MultiMeshInstance3D.new()
		_mmi.name = "GridOverlay"
		_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mmi)

	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * tile_size * tile_fill
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	plane.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true  # must be set before instance_count
	mm.mesh = plane
	mm.instance_count = grid_size.x * grid_size.y
	var origin := _local_origin()
	for y in grid_size.y:
		for x in grid_size.x:
			var pos := origin + Vector3((x + 0.5) * tile_size, 0.02, (y + 0.5) * tile_size)
			mm.set_instance_transform(_index(Vector2i(x, y)), Transform3D(Basis.IDENTITY, pos))
	_mmi.multimesh = mm
	refresh_all()


# --- Coordinates ---

func _local_origin() -> Vector3:
	return -Vector3(grid_size.x, 0.0, grid_size.y) * tile_size * 0.5


## World position of the -X/-Z corner of cell (0,0). Assumes the grid node is not rotated/scaled.
func get_grid_origin() -> Vector3:
	return global_position + _local_origin()


## World-space center of a cell, on the grid plane.
func grid_to_world(cell: Vector2i) -> Vector3:
	var o := get_grid_origin()
	return Vector3(o.x + (cell.x + 0.5) * tile_size, global_position.y, o.z + (cell.y + 0.5) * tile_size)


func world_to_grid(world_pos: Vector3) -> Vector2i:
	var local := world_pos - get_grid_origin()
	return Vector2i(floori(local.x / tile_size), floori(local.z / tile_size))


func is_in_bounds(cell: Vector2i) -> bool:
	return astar.is_in_boundsv(cell)


## Projects a screen position onto the grid plane. Returns NO_CELL if it misses the grid.
func screen_to_cell(camera: Camera3D, screen_pos: Vector2) -> Vector2i:
	if camera == null:
		return NO_CELL
	var plane := Plane(Vector3.UP, global_position.y)
	var hit: Variant = plane.intersects_ray(camera.project_ray_origin(screen_pos), camera.project_ray_normal(screen_pos))
	if hit == null:
		return NO_CELL
	var cell := world_to_grid(hit as Vector3)
	return cell if is_in_bounds(cell) else NO_CELL


# --- Obstacles & occupancy ---

func set_cell_blocked(cell: Vector2i, blocked: bool) -> void:
	if not is_in_bounds(cell):
		return
	if blocked:
		_blocked[cell] = true
	else:
		_blocked.erase(cell)
	_sync_solid(cell)
	_refresh_cell(cell)


func is_cell_blocked(cell: Vector2i) -> bool:
	return _blocked.has(cell)


func set_occupant(cell: Vector2i, unit: Node) -> void:
	if not is_in_bounds(cell):
		return
	if unit == null:
		_occupants.erase(cell)
	else:
		_occupants[cell] = unit
	_sync_solid(cell)


func get_occupant(cell: Vector2i) -> Node:
	return _occupants.get(cell, null)


## All nodes currently occupying a cell.
func get_all_occupants() -> Array[Node]:
	var result: Array[Node] = []
	result.assign(_occupants.values())
	return result


func move_occupant(from: Vector2i, to: Vector2i, unit: Node) -> void:
	if _occupants.get(from) == unit:
		set_occupant(from, null)
	set_occupant(to, unit)


## In bounds, not an obstacle, not occupied.
func is_cell_walkable(cell: Vector2i) -> bool:
	return is_in_bounds(cell) and not _blocked.has(cell) and not _occupants.has(cell)


func _sync_solid(cell: Vector2i) -> void:
	if is_in_bounds(cell):
		astar.set_point_solid(cell, _blocked.has(cell) or _occupants.has(cell))


# --- Distance & paths ---

## Manhattan distance (grid movement is 4-directional).
func get_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Shortest path from -> to, both included. The start cell may be occupied (by the mover).
## Returns [] if unreachable.
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_in_bounds(from) or not is_cell_walkable(to):
		return []
	var start_was_solid := astar.is_point_solid(from)
	astar.set_point_solid(from, false)
	var path: Array[Vector2i] = astar.get_id_path(from, to)
	astar.set_point_solid(from, start_was_solid)
	return path


## Number of steps along the shortest path, or -1 if unreachable.
func get_path_cost(from: Vector2i, to: Vector2i) -> int:
	var path := find_path(from, to)
	return path.size() - 1 if not path.is_empty() else -1


## Cells reachable within move_range steps (BFS), excluding the start cell.
func get_reachable_cells(from: Vector2i, move_range: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var dist: Dictionary = {from: 0}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		var d: int = dist[cur]
		if d >= move_range:
			continue
		for dir in DIRS_4:
			var nxt := cur + dir
			if dist.has(nxt) or not is_cell_walkable(nxt):
				continue
			dist[nxt] = d + 1
			result.append(nxt)
			queue.append(nxt)
	return result


## Cells with Manhattan distance in [min_range, max_range] from center (ignores units, skips obstacles).
func get_cells_in_range(center: Vector2i, min_range: int, max_range: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dy in range(-max_range, max_range + 1):
		for dx in range(-max_range, max_range + 1):
			var cell := center + Vector2i(dx, dy)
			var d := absi(dx) + absi(dy)
			if d >= min_range and d <= max_range and is_in_bounds(cell) and not _blocked.has(cell):
				result.append(cell)
	return result


# --- Highlights ---

func show_reachable(cells: Array[Vector2i]) -> void:
	_replace_set(_reachable, cells)


func show_targets(cells: Array[Vector2i]) -> void:
	_replace_set(_targets, cells)


func show_path(cells: Array[Vector2i]) -> void:
	_replace_set(_path, cells)


func set_hover(cell: Vector2i) -> void:
	var new_hover := cell if is_in_bounds(cell) else NO_CELL
	if new_hover == _hover:
		return
	var old := _hover
	_hover = new_hover
	_refresh_cell(old)
	_refresh_cell(_hover)
	cell_hovered.emit(_hover)


func get_hover() -> Vector2i:
	return _hover


func clear_highlights() -> void:
	_reachable.clear()
	_targets.clear()
	_path.clear()
	refresh_all()


func refresh_all() -> void:
	if _mmi == null or _mmi.multimesh == null:
		return
	for y in grid_size.y:
		for x in grid_size.x:
			_refresh_cell(Vector2i(x, y))


func get_cell_color(cell: Vector2i) -> Color:
	return _color_for(cell)


func _replace_set(target: Dictionary, cells: Array[Vector2i]) -> void:
	var dirty: Array = target.keys()
	target.clear()
	for c in cells:
		target[c] = true
	dirty.append_array(cells)
	for c: Vector2i in dirty:
		_refresh_cell(c)


func _refresh_cell(cell: Vector2i) -> void:
	if not is_in_bounds(cell) or _mmi == null or _mmi.multimesh == null:
		return
	_mmi.multimesh.set_instance_color(_index(cell), _color_for(cell))


func _color_for(cell: Vector2i) -> Color:
	if cell == _hover:
		return color_hover
	if _path.has(cell):
		return color_path
	if _targets.has(cell):
		return color_target
	if _reachable.has(cell):
		return color_reachable
	if _blocked.has(cell):
		return color_blocked
	return color_base if show_base_grid else Color(0, 0, 0, 0)


func _index(cell: Vector2i) -> int:
	return cell.y * grid_size.x + cell.x
