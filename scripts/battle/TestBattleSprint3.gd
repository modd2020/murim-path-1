extends Node3D
## Sprint 3 combat sandbox: TurnManager + SkillExecutor + StatusProcessor on the Sprint 2 grid.
## Controls (player turns):
##   LMB          — Move mode: walk to a blue cell / attack an adjacent enemy (red).
##                  Skill mode: use the selected skill on a red cell.
##   1 / 2        — select class skill 1 / 2 (Qi shown in HUD)     A — basic attack mode
##   M / Esc      — back to move mode                              Enter / Tab — end turn
##   P            — toggle enemy AI (off = enemies pass, handy for setting up backstabs)
##   Space        — focus camera on active unit                    R — restart scene
##   Camera       — RMB drag / Q E orbit, wheel zoom
## Every combat event is printed to the console and shown in the on-screen log.

enum Mode { MOVE, ATTACK, SKILL }

@export var enemy_ai_enabled: bool = true
@export var ai_step_delay: float = 0.45  ## Pause between AI decisions (0 = instant, used by tests).
@export var log_lines_shown: int = 14
@export var obstacle_block_height: float = 0.5

@onready var grid: BattleGrid = $BattleGrid
@onready var cam: OrbitCamera3D = $OrbitCamera3D
@onready var turn_manager: TurnManager = $TurnManager
@onready var executor: SkillExecutor = $SkillExecutor
@onready var status_processor: StatusProcessor = $StatusProcessor
@onready var info_label: Label = get_node_or_null("HUD/Info")
@onready var log_label: Label = get_node_or_null("HUD/Log")

var mode: Mode = Mode.MOVE
var selected_skill_id: String = ""
var busy: bool = false
var players: Array[BaseUnit] = []
var enemies: Array[BaseUnit] = []
var _log: Array[String] = []
var _move_cells: Dictionary = {}
var _target_cells: Dictionary = {}
var _hover_oa_preview: int = 0


func _ready() -> void:
	_register_obstacles()
	for child in $Units.get_children():
		var u := child as BaseUnit
		if u == null:
			continue
		u.camera_node = cam
		u.place_on_grid(grid, u.get_meta("start_cell", Vector2i.ZERO))
		if u.has_meta("start_facing"):
			u.facing_dir = u.get_meta("start_facing")
		(players if u.team == TurnManager.PLAYER_TEAM else enemies).append(u)

	var bus := get_node("/root/EventBus")
	bus.combat_log.connect(_on_combat_log)
	executor.setup(grid, status_processor)
	var party := get_node_or_null("/root/PartyManager")
	executor.is_night = party != null and bool(party.is_night)
	bus.time_of_day_changed.connect(_on_time_of_day_changed)
	bus.unit_died.connect(_on_unit_died_for_quests)
	turn_manager.setup(players, enemies, status_processor)
	turn_manager.turn_started.connect(_on_turn_started)
	turn_manager.battle_ended.connect(_on_battle_ended)
	CombatRules.refresh_engagement(grid)
	turn_manager.start_battle.call_deferred()


func _process(_delta: float) -> void:
	_update_info()


# --- Input ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_hover((event as InputEventMouseMotion).position)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _player_can_input():
			_on_cell_clicked(grid.screen_to_cell(cam.get_camera(), mb.position))
		return
	if not (event is InputEventKey) or not (event as InputEventKey).pressed or (event as InputEventKey).echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_1, KEY_2:
			if _player_can_input():
				var idx := 0 if (event as InputEventKey).physical_keycode == KEY_1 else 1
				select_skill(idx)
		KEY_A:
			if _player_can_input():
				set_mode(Mode.ATTACK)
		KEY_M, KEY_ESCAPE:
			set_mode(Mode.MOVE)
		KEY_ENTER, KEY_KP_ENTER, KEY_TAB:
			if _player_can_input():
				end_turn()
		KEY_P:
			enemy_ai_enabled = not enemy_ai_enabled
			CombatRules.log_event("Enemy AI %s" % ("ON" if enemy_ai_enabled else "OFF (enemies pass)"))
		KEY_SPACE:
			if turn_manager.active_unit:
				cam.focus_target(turn_manager.active_unit.global_position)
		KEY_R:
			get_tree().reload_current_scene()


func _player_can_input() -> bool:
	return not busy and not turn_manager.is_battle_over and turn_manager.is_player_turn()


func _on_cell_clicked(c: Vector2i) -> void:
	if c == BattleGrid.NO_CELL:
		return
	match mode:
		Mode.MOVE:
			var occupant := grid.get_occupant(c) as BaseUnit
			if occupant and CombatRules.are_enemies(turn_manager.active_unit, occupant):
				request_basic_attack(c)
			else:
				request_move(c)
		Mode.ATTACK:
			request_basic_attack(c)
		Mode.SKILL:
			request_skill(selected_skill_id, c)


# --- Player actions (public so the automated test can drive them; all awaitable) ---

func request_move(target: Vector2i) -> bool:
	var unit := turn_manager.active_unit
	if unit == null or busy or not _move_cells.has(target):
		return false
	var path := grid.find_path(unit.cell, target)
	if path.is_empty() or path.size() - 1 > turn_manager.get_move_points(unit):
		return false
	busy = true
	grid.clear_highlights()
	var res := await executor.execute_move(unit, path)
	turn_manager.spend_move_points(unit, int(res["tiles"]))
	busy = false
	_after_action(unit)
	return true


func request_basic_attack(target: Vector2i) -> bool:
	var unit := turn_manager.active_unit
	if unit == null or busy or not turn_manager.can_act(unit):
		return false
	var r := executor.get_basic_attack_range()
	var d := grid.get_distance(unit.cell, target)
	var victim := grid.get_occupant(target) as BaseUnit
	if victim == null or not CombatRules.are_enemies(unit, victim) or d < r.x or d > r.y:
		return false
	busy = true
	var res := await executor.execute_basic_attack(unit, target)
	if res.get("ok", false):
		turn_manager.consume_action(unit)
	busy = false
	_after_action(unit)
	return bool(res.get("ok", false))


func request_skill(skill_id: String, target: Vector2i) -> bool:
	var unit := turn_manager.active_unit
	if unit == null or busy or skill_id == "":
		return false
	if not turn_manager.can_act(unit):
		CombatRules.log_event("%s has already acted this turn" % unit.display_name)
		return false
	var err := executor.validate_skill(unit, skill_id, target)
	if err != "":
		CombatRules.log_event("Can't use %s: %s" % [skill_id, err])
		return false
	busy = true
	var res := await executor.execute_skill(unit, skill_id, target)
	if res.get("ok", false):
		turn_manager.consume_action(unit)
	busy = false
	set_mode(Mode.MOVE)
	_after_action(unit)
	return bool(res.get("ok", false))


func end_turn() -> void:
	if busy or turn_manager.active_unit == null:
		return
	grid.clear_highlights()
	turn_manager.end_current_turn()


func select_skill(index: int) -> void:
	var unit := turn_manager.active_unit
	if unit == null:
		return
	var skills := _skills_of(unit)
	if index < 0 or index >= skills.size():
		return
	selected_skill_id = String(skills[index]["id"])
	set_mode(Mode.SKILL)


func set_mode(new_mode: Mode) -> void:
	mode = new_mode
	if mode != Mode.SKILL:
		selected_skill_id = ""
	_refresh_highlights()


# --- Turn flow ---

func _on_turn_started(unit: BaseUnit) -> void:
	cam.occlusion_target = unit
	cam.focus_target(unit.global_position)
	set_mode(Mode.MOVE)
	if unit.team == TurnManager.ENEMY_TEAM and turn_manager.get_skip_reason(unit) == "":
		_run_enemy_turn.call_deferred(unit)


func _after_action(unit: BaseUnit) -> void:
	if turn_manager.check_battle_over():
		grid.clear_highlights()
		return
	if unit.is_defeated() and turn_manager.is_active(unit):
		CombatRules.log_event("%s fell during their own turn" % unit.display_name)
		end_turn()
		return
	_refresh_highlights()


## Night (PartyManager.is_night): shorter ranged reach + stronger backstabs (combat_rules.json "night").
## The scene's DayNightLighting node handles the look on its own.
func _on_time_of_day_changed(night: bool) -> void:
	executor.is_night = night
	CombatRules.log_event("Night falls: ranged reach -%d, backstab x%s" % [
		int(executor.get_night_rule("ranged_range_penalty", 0)), executor.get_backstab_mult()] if night else "Day breaks")
	_refresh_highlights()


## Fallen enemies feed quest objectives: EventBus.enemy_defeated(meta "quest_tag", else class_id).
func _on_unit_died_for_quests(unit_id: String) -> void:
	for e in enemies:
		if e.unit_id == unit_id:
			get_node("/root/EventBus").enemy_defeated.emit(String(e.get_meta("quest_tag", e.class_id)))
			return


func _on_battle_ended(_winning_team: int) -> void:
	grid.clear_highlights()


# --- Enemy AI (simple: approach nearest player, attack with best usable skill or basic attack) ---

func _run_enemy_turn(unit: BaseUnit) -> void:
	if not turn_manager.is_active(unit) or turn_manager.is_battle_over:
		return
	busy = true
	await _ai_pause()
	if enemy_ai_enabled:
		var target := _nearest_player(unit)
		var attacked := false
		if target:
			attacked = await _ai_try_attack(unit, target)
		if target and not attacked:
			var dest := _ai_pick_destination(unit, target)
			if dest != unit.cell:
				var res := await executor.execute_move(unit, grid.find_path(unit.cell, dest))
				turn_manager.spend_move_points(unit, int(res["tiles"]))
				await _ai_pause()
			if not unit.is_defeated():
				await _ai_try_attack(unit, target)
	else:
		CombatRules.log_event("%s waits (enemy AI off)" % unit.display_name)
	busy = false
	if turn_manager.is_active(unit) and not turn_manager.check_battle_over():
		turn_manager.end_current_turn()


func _ai_pause() -> void:
	if ai_step_delay > 0.0:
		await get_tree().create_timer(ai_step_delay).timeout


## Uses the first damaging skill that is valid on target, else a basic attack if adjacent.
func _ai_try_attack(unit: BaseUnit, target: BaseUnit) -> bool:
	if not turn_manager.can_act(unit) or target.is_defeated():
		return false
	for skill in _skills_of(unit):
		if float(skill.get("dmg_mult", 0.0)) > 0.0 and executor.validate_skill(unit, String(skill["id"]), target.cell) == "":
			var res := await executor.execute_skill(unit, String(skill["id"]), target.cell)
			if res.get("ok", false):
				turn_manager.consume_action(unit)
				return true
	var r := executor.get_basic_attack_range()
	var d := grid.get_distance(unit.cell, target.cell)
	if d >= r.x and d <= r.y:
		var res2 := await executor.execute_basic_attack(unit, target.cell)
		if res2.get("ok", false):
			turn_manager.consume_action(unit)
			return true
	return false


## Reachable cell from which the unit can hit the target (preferring the shortest walk),
## otherwise the reachable cell closest to the target.
func _ai_pick_destination(unit: BaseUnit, target: BaseUnit) -> Vector2i:
	var best := unit.cell
	var best_score := INF
	var ranges: Array[Vector2i] = [executor.get_basic_attack_range()]
	for skill in _skills_of(unit):
		if float(skill.get("dmg_mult", 0.0)) > 0.0 and unit.current_qi >= int(skill.get("qi_cost", 0)):
			ranges.append(executor.get_skill_range(unit, skill))
	var options := grid.get_reachable_cells(unit.cell, turn_manager.get_move_points(unit))
	options.append(unit.cell)
	for c in options:
		var d := grid.get_distance(c, target.cell)
		var in_range := ranges.any(func(r: Vector2i) -> bool: return d >= r.x and d <= r.y)
		var cost := 0 if c == unit.cell else grid.get_path_cost(unit.cell, c)
		var score := float(cost) if in_range else 1000.0 + d * 10.0 + cost
		if score < best_score:
			best_score = score
			best = c
	return best


func _nearest_player(unit: BaseUnit) -> BaseUnit:
	var best: BaseUnit = null
	var best_d := 1 << 30
	for p in players:
		if not p.is_defeated():
			var d := grid.get_distance(unit.cell, p.cell)
			if d < best_d:
				best_d = d
				best = p
	return best


# --- Highlights & HUD ---

func _refresh_highlights() -> void:
	_move_cells.clear()
	_target_cells.clear()
	var empty: Array[Vector2i] = []
	var unit := turn_manager.active_unit
	if unit == null or not turn_manager.is_player_turn() or busy:
		grid.clear_highlights()
		return
	var move: Array[Vector2i] = []
	var targets: Array[Vector2i] = []
	match mode:
		Mode.MOVE:
			move = grid.get_reachable_cells(unit.cell, turn_manager.get_move_points(unit))
			if turn_manager.can_act(unit):
				for e in CombatRules.get_adjacent_enemies(unit, unit.cell, grid):
					targets.append(e.cell)
		Mode.ATTACK:
			var r := executor.get_basic_attack_range()
			targets = grid.get_cells_in_range(unit.cell, r.x, r.y)
		Mode.SKILL:
			targets = executor.get_target_cells(unit, executor.get_skill(selected_skill_id))
	for c in move:
		_move_cells[c] = true
	for c in targets:
		_target_cells[c] = true
	grid.show_reachable(move)
	grid.show_targets(targets)
	grid.show_path(empty)


func _update_hover(screen_pos: Vector2) -> void:
	var c := grid.screen_to_cell(cam.get_camera(), screen_pos)
	grid.set_hover(c)
	var empty: Array[Vector2i] = []
	_hover_oa_preview = 0
	if mode == Mode.MOVE and _player_can_input() and _move_cells.has(c):
		var path := grid.find_path(turn_manager.active_unit.cell, c)
		grid.show_path(path)
		_hover_oa_preview = CombatRules.preview_opportunity_attacks(turn_manager.active_unit, path, grid, status_processor)
	else:
		grid.show_path(empty)


func _on_combat_log(message: String) -> void:
	_log.append(message)
	while _log.size() > log_lines_shown:
		_log.pop_front()
	if log_label:
		log_label.text = "\n".join(_log)


func _update_info() -> void:
	if info_label == null:
		return
	var u := turn_manager.active_unit
	var lines: Array[String] = []
	if turn_manager.is_battle_over:
		lines.append("Battle over — press R to restart")
	elif u:
		lines.append("Round %d | %s's turn (%s) | MP %d | Action %s | Qi %d/%d | Mode %s%s | Enemy AI %s" % [
			turn_manager.round_number, u.display_name, "PLAYER" if u.team == 0 else "ENEMY",
			turn_manager.get_move_points(u), "ready" if turn_manager.can_act(u) else "used",
			u.current_qi, u.max_qi, Mode.keys()[mode],
			(" [" + selected_skill_id + "]") if mode == Mode.SKILL else "", "ON" if enemy_ai_enabled else "OFF"])
		var skill_txt: Array[String] = []
		var skills := _skills_of(u)
		for i in skills.size():
			skill_txt.append("%d: %s (Qi %d)" % [i + 1, skills[i].get("name_th", skills[i]["id"]), int(skills[i].get("qi_cost", 0))])
		lines.append("Skills  " + "   ".join(skill_txt))
	if _hover_oa_preview > 0:
		lines.append("! This path provokes %d opportunity attack(s)" % _hover_oa_preview)
	lines.append("LMB move/attack · 1/2 skill · A attack · M/Esc move · Enter end turn · P enemy AI · Space focus · R restart")
	info_label.text = "\n".join(lines)


func _skills_of(unit: BaseUnit) -> Array[Dictionary]:
	var dm := get_node_or_null("/root/DataManager")
	var result: Array[Dictionary] = []
	if dm:
		result = dm.get_skills_for_class(unit.class_id)
	return result


func _register_obstacles() -> void:
	for obstacle in $Obstacles.get_children():
		for mesh in obstacle.find_children("*", "MeshInstance3D", true, false):
			var mi := mesh as MeshInstance3D
			var aabb := mi.global_transform * mi.get_aabb()
			for y in grid.grid_size.y:
				for x in grid.grid_size.x:
					var p := grid.grid_to_world(Vector2i(x, y)) + Vector3.UP * obstacle_block_height
					if aabb.has_point(p):
						grid.set_cell_blocked(Vector2i(x, y), true)
