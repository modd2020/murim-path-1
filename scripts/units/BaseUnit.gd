class_name BaseUnit
extends Node3D
## 2.5D battle unit: Y-billboard Sprite3D with 8-way facing relative to the camera,
## cell-by-cell movement on a BattleGrid, basic animation states, and UnitStats-backed HP/Qi.
##
## Sprite sheet convention (hframes = frames per action, 5 direction rows drawn facing screen-right):
##   row 0 = S (front), 1 = SE, 2 = E, 3 = NE, 4 = N (back); SW/W/NW mirror rows 1-3 via flip_h.
##   If state_rows_in_sheet is true, the sheet stacks one 5-row block per AnimState (vframes = 30).

signal movement_finished(unit: BaseUnit)
signal state_changed(unit: BaseUnit, new_state: AnimState)

enum AnimState { IDLE, WALK, ATTACK, HIT, KNOCKDOWN, DEFEATED }

## Facing index 0..7 (screen compass, clockwise from S): 0 S, 1 SW, 2 W, 3 NW, 4 N, 5 NE, 6 E, 7 SE.
const DIR_NAMES: Array[String] = ["S", "SW", "W", "NW", "N", "NE", "E", "SE"]
const DIR_ROW: Array[int] = [0, 1, 2, 3, 4, 3, 2, 1]
const DIR_FLIP: Array[bool] = [false, true, true, true, false, false, false, false]
const DIRECTION_ROWS := 5

## Per-state playback: fps, loop, and duration for one-shot states (seconds).
const ANIM_CONFIG := {
	AnimState.IDLE: {"fps": 2.0, "loop": true},
	AnimState.WALK: {"fps": 8.0, "loop": true},
	AnimState.ATTACK: {"fps": 10.0, "loop": false, "duration": 0.45},
	AnimState.HIT: {"fps": 10.0, "loop": false, "duration": 0.3},
	AnimState.KNOCKDOWN: {"fps": 8.0, "loop": false, "duration": 0.5},
	AnimState.DEFEATED: {"fps": 8.0, "loop": false},
}

@export_group("Identity")
@export var unit_id: String = "unit"
@export var display_name: String = "Unit"
@export var class_id: String = "novice_0"
@export var team: int = 0  ## 0 = player, 1 = enemy.

@export_group("Stats")
@export var stats: UnitStats
@export var default_move_range: int = 4  ## Used only if class data has no "move_range".
@export var move_speed_tiles_per_sec: float = 4.0

@export_group("Visuals")
@export var sprite_sheet: Texture2D  ## Leave empty to use a generated placeholder.
@export var placeholder_color: Color = Color(0.25, 0.45, 0.85)
@export var state_rows_in_sheet: bool = false
@export var camera_node: Node3D  ## If set, facing is re-evaluated every frame (camera can orbit).
@export var show_overhead_stats: bool = true  ## false = overhead label shows name/status only (HUD hover bar shows HP/Qi).
@export var hover_height: float = 2.0  ## World height of the head, used for hover picking and the HUD world bar.

var cell: Vector2i = Vector2i(-1, -1)
var facing_dir: Vector3 = Vector3.BACK
var dir_index: int = 0
var state: AnimState = AnimState.IDLE
var is_moving: bool = false
var class_data: Dictionary = {}
var max_hp: int = 1
var current_hp: int = 1
var max_qi: int = 0
var current_qi: int = 0

## Runtime combat state (owned by StatusProcessor / SkillExecutor / CombatRules — UI only reads it).
var statuses: Dictionary = {}  # status_id -> {"turns": int, "source_id": String}
var buffs: Dictionary = {}     # effect key (from skill buff_effect) -> {"value": Variant, "turns": int, "skill_id": String}
var is_engaged: bool = false

var _anim_time: float = 0.0
var _using_placeholder: bool = false
@onready var sprite: Sprite3D = $Sprite3D
@onready var name_label: Label3D = get_node_or_null("NameLabel")


func _ready() -> void:
	_setup_sprite()
	_init_stats()
	_update_label()
	play_state(AnimState.IDLE)


func _process(delta: float) -> void:
	if camera_node:
		update_facing_8way(facing_dir, camera_node)
	_advance_animation(delta)


# --- Setup ---

func _setup_sprite() -> void:
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if sprite_sheet:
		sprite.texture = sprite_sheet
		_using_placeholder = false
	else:
		sprite.texture = PlaceholderSpriteSheet.build(placeholder_color)
		sprite.hframes = PlaceholderSpriteSheet.FRAMES
		sprite.vframes = PlaceholderSpriteSheet.ROWS
		_using_placeholder = true
	# Feet on the ground: lift sprite by half its world height.
	var frame_h := float(sprite.texture.get_height()) / maxf(1.0, sprite.vframes)
	sprite.position.y = frame_h * sprite.pixel_size * 0.5


func _init_stats() -> void:
	if stats == null:
		stats = UnitStats.new()
	else:
		stats = stats.duplicate()  # don't share a .tres between instances
	var dm := get_node_or_null("/root/DataManager")
	if dm:
		class_data = dm.get_class_data(class_id)
		if class_data.is_empty():
			push_warning("BaseUnit %s: unknown class_id '%s'" % [unit_id, class_id])
	max_hp = stats.get_max_hp(class_data)
	max_qi = stats.get_max_qi(class_data)
	current_hp = max_hp
	current_qi = max_qi


func get_move_range() -> int:
	return int(class_data.get("move_range", default_move_range))


func get_initiative() -> int:
	return stats.get_initiative(class_data)


# --- Facing ---

## Computes the 0..7 direction of facing_dir as seen from camera_node, and updates the sprite
## row / flip accordingly. camera_node may be an OrbitCamera3D or any Node3D (e.g. Camera3D).
func update_facing_8way(new_facing: Vector3, cam: Node3D) -> int:
	var f := Vector3(new_facing.x, 0.0, new_facing.z)
	if f.length_squared() < 0.0001:
		return dir_index
	facing_dir = f.normalized()

	var cam_fwd := Vector3.FORWARD
	var cam_right := Vector3.RIGHT
	if cam and cam.has_method("get_camera_forward_xz"):
		cam_fwd = cam.call("get_camera_forward_xz")
		cam_right = cam.call("get_camera_right_xz")
	elif cam:
		cam_fwd = Vector3(-cam.global_basis.z.x, 0.0, -cam.global_basis.z.z).normalized()
		cam_right = Vector3(cam.global_basis.x.x, 0.0, cam.global_basis.x.z).normalized()

	dir_index = compute_dir_index(facing_dir, cam_fwd, cam_right)
	_apply_frame()
	return dir_index


## Pure function: facing relative to camera -> 0..7 (0 = facing the viewer, 4 = facing away).
static func compute_dir_index(facing: Vector3, cam_forward_xz: Vector3, cam_right_xz: Vector3) -> int:
	var fx := facing.dot(cam_right_xz)    # + = toward screen right
	var fz := facing.dot(cam_forward_xz)  # + = away from viewer (screen up)
	var angle := atan2(-fx, -fz)          # 0 at S, increasing clockwise on screen
	return posmod(roundi(angle / (PI / 4.0)), 8)


func face_cell(target_cell: Vector2i, grid: BattleGrid) -> void:
	var d := grid.grid_to_world(target_cell) - global_position
	if d.length_squared() > 0.0001:
		facing_dir = Vector3(d.x, 0.0, d.z).normalized()
		update_facing_8way(facing_dir, camera_node)


# --- Grid placement & movement ---

func place_on_grid(grid: BattleGrid, new_cell: Vector2i) -> void:
	if grid.get_occupant(cell) == self:
		grid.set_occupant(cell, null)
	cell = new_cell
	global_position = grid.grid_to_world(new_cell)
	grid.set_occupant(new_cell, self)


## Walks cell by cell along path_cells (the start cell may be included and is skipped).
## Awaitable; emits movement_finished at the end.
func move_along_path(path_cells: Array[Vector2i], grid: BattleGrid) -> void:
	if is_moving or path_cells.is_empty() or state == AnimState.DEFEATED:
		return
	is_moving = true
	play_state(AnimState.WALK)
	var step_time := 1.0 / maxf(0.1, move_speed_tiles_per_sec)
	var bus := get_node_or_null("/root/EventBus")

	for next_cell in path_cells:
		if next_cell == cell:
			continue
		var target := grid.grid_to_world(next_cell)
		var d := target - global_position
		update_facing_8way(Vector3(d.x, 0.0, d.z), camera_node)
		var tween := create_tween()
		tween.tween_property(self, "global_position", target, step_time)
		await tween.finished
		var from_cell := cell
		grid.move_occupant(from_cell, next_cell, self)
		cell = next_cell
		if bus:
			bus.unit_moved.emit(unit_id, from_cell, next_cell)

	is_moving = false
	play_state(AnimState.IDLE)
	movement_finished.emit(self)


# --- Animation ---

func play_state(new_state: AnimState) -> void:
	if state == AnimState.DEFEATED and new_state != AnimState.DEFEATED:
		return
	state = new_state
	_anim_time = 0.0
	_apply_state_visuals()
	_apply_frame()
	state_changed.emit(self, state)


func play_attack_toward(target_cell: Vector2i, grid: BattleGrid) -> void:
	face_cell(target_cell, grid)
	play_state(AnimState.ATTACK)


func _advance_animation(delta: float) -> void:
	_anim_time += delta
	var cfg: Dictionary = ANIM_CONFIG[state]
	if not cfg["loop"] and cfg.has("duration") and _anim_time >= float(cfg["duration"]):
		if state in [AnimState.ATTACK, AnimState.HIT]:
			play_state(AnimState.IDLE if not is_moving else AnimState.WALK)
			return
	_apply_frame()


func _apply_frame() -> void:
	if sprite == null:
		return
	var cfg: Dictionary = ANIM_CONFIG[state]
	var frames := maxi(1, sprite.hframes)
	var f := int(_anim_time * float(cfg["fps"]))
	f = f % frames if cfg["loop"] else mini(f, frames - 1)
	if state == AnimState.IDLE and _using_placeholder:
		f = 0  # placeholder sheet only has a walk cycle; idle holds the standing frame
	var row := DIR_ROW[dir_index]
	if state_rows_in_sheet:
		row += int(state) * DIRECTION_ROWS
	sprite.frame_coords = Vector2i(f, mini(row, sprite.vframes - 1))
	sprite.flip_h = DIR_FLIP[dir_index]


## Placeholder feedback for states without dedicated sheet rows (tint / squash).
func _apply_state_visuals() -> void:
	if sprite == null:
		return
	sprite.scale = Vector3.ONE
	match state:
		AnimState.ATTACK:
			sprite.modulate = Color(1.0, 0.8, 0.55)
		AnimState.HIT:
			sprite.modulate = Color(1.0, 0.35, 0.35)
		AnimState.KNOCKDOWN:
			sprite.modulate = Color(0.75, 0.75, 0.9)
			sprite.scale = Vector3(1.2, 0.55, 1.0)
		AnimState.DEFEATED:
			sprite.modulate = Color(0.35, 0.35, 0.35)
			sprite.scale = Vector3(1.2, 0.4, 1.0)
		_:
			sprite.modulate = Color.WHITE


# --- HP / Qi (stats come from UnitStats + class data) ---

func apply_hp_delta(delta: int) -> void:
	if state == AnimState.DEFEATED:
		return
	var old := current_hp
	current_hp = clampi(current_hp + delta, 0, max_hp)
	var bus := get_node_or_null("/root/EventBus")
	if bus:
		bus.unit_hp_changed.emit(unit_id, current_hp, max_hp, current_hp - old)
	_update_label()
	if current_hp <= 0:
		play_state(AnimState.DEFEATED)
		if bus:
			bus.unit_died.emit(unit_id)
	elif delta < 0:
		play_state(AnimState.HIT)


func try_spend_qi(amount: int) -> bool:
	if amount > current_qi:
		return false
	var bus := get_node_or_null("/root/EventBus")
	current_qi -= amount
	if bus:
		bus.unit_qi_changed.emit(unit_id, current_qi, max_qi, -amount)
	_update_label()
	return true


## Restores Qi up to max_qi. Returns the amount actually restored.
func restore_qi(amount: int) -> int:
	var old := current_qi
	current_qi = clampi(current_qi + amount, 0, max_qi)
	var gained := current_qi - old
	if gained != 0:
		var bus := get_node_or_null("/root/EventBus")
		if bus:
			bus.unit_qi_changed.emit(unit_id, current_qi, max_qi, gained)
		_update_label()
	return gained


func is_defeated() -> bool:
	return current_hp <= 0 or state == AnimState.DEFEATED


func has_status(status_id: String) -> bool:
	return statuses.has(status_id)


## Call after statuses / buffs / engagement change so the overhead label stays in sync.
func refresh_label() -> void:
	_update_label()


func _update_label() -> void:
	if name_label == null:
		return
	var tags: Array[String] = []
	if is_engaged:
		tags.append("ENGAGED")
	for sid: String in statuses:
		tags.append("%s:%d" % [sid, int(statuses[sid]["turns"])])
	for key: String in buffs:
		tags.append("+" + key)
	var text := display_name
	if show_overhead_stats:
		text += "\nHP %d/%d  Qi %d/%d" % [current_hp, max_hp, current_qi, max_qi]
	if not tags.is_empty():
		text += "\n[" + " ".join(tags) + "]"
	name_label.text = text
