extends SceneTree
## Sprint 4 verification: CombatHUD layout, EventBus wiring, skill bar locking, Qi bar updates,
## quick items, end turn, hover world bar — driven with real input events pushed into the viewport.
## Run WINDOWED (opens a window for a few seconds; exit code 0 = pass, 1 = fail):
##   godot --path . --rendering-driver opengl3 --script res://TestSprint4.gd
## Headless Godot doesn't route mouse events through GUI picking, so the click tests can't run there.

const SCENE := "res://scenes/battle/TestBattleSprint4.tscn"

var _passed: int = 0
var _failed: int = 0
var _panels_requested: Array[String] = []
var _hovered: Array = []
var _cancelled: int = 0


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
		await process_frame


func _click(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		root.push_input(ev)
	await _frames(2)


## Right button press/release at pos; drag_px > 0 moves the pointer while held (camera orbit drag).
func _rclick(pos: Vector2, drag_px: float = 0.0) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	root.push_input(down)
	var p := pos
	var steps := 4 if drag_px > 0.0 else 0
	for i in steps:
		var m := InputEventMouseMotion.new()
		m.relative = Vector2(drag_px / steps, 0)
		p += m.relative
		m.position = p
		m.global_position = p
		m.button_mask = MOUSE_BUTTON_MASK_RIGHT
		root.push_input(m)
		await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_RIGHT
	up.pressed = false
	up.position = p
	up.global_position = p
	root.push_input(up)
	await _frames(2)


func _hover(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion)
	await _frames(2)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		root.push_input(ev)
	await _frames(2)


func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _wait_idle(scene: Node) -> void:
	for i in 600:
		await process_frame
		if not scene.busy:
			return


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("TestSprint4 needs a window: headless mode has no GUI mouse picking. Run:\n"
			+ "  godot --path . --rendering-driver opengl3 --script res://TestSprint4.gd")
		quit(2)
		return
	var scene: Node3D = (load(SCENE) as PackedScene).instantiate()
	scene.enemy_ai_enabled = false
	scene.ai_step_delay = 0.0
	scene.get_node("SkillExecutor").attack_impact_delay = 0.0
	root.add_child(scene)
	var bus := root.get_node("/root/EventBus")
	bus.hud_panel_requested.connect(func(n: String) -> void: _panels_requested.append(n))
	bus.unit_hovered.connect(func(u: Node) -> void: _hovered.append(u))
	bus.action_cancelled.connect(func() -> void: _cancelled += 1)
	await _frames(10)

	var hud: CombatHUD = scene.hud
	var grid: BattleGrid = scene.grid
	var tm: TurnManager = scene.turn_manager
	var ex: SkillExecutor = scene.executor
	var sp: StatusProcessor = scene.status_processor
	var cam3d: Camera3D = scene.cam.get_camera()
	var hero: BaseUnit = scene.get_node("Units/Hero")
	var sw: BaseUnit = scene.get_node("Units/Swordsman")
	var bandit: BaseUnit = scene.get_node("Units/Bandit")
	var archer: BaseUnit = scene.get_node("Units/Archer")
	var dm := root.get_node("/root/DataManager")
	ex.debug_force_hit = 1

	print("\n-- EventBus & data --")
	for sig: String in ["skill_selected", "basic_attack_requested", "defend_stance_requested", "quick_item_used",
			"end_turn_requested", "hud_panel_requested", "unit_hovered", "action_cancelled", "action_cancel_requested"]:
		_check(bus.has_signal(sig), "EventBus.%s declared" % sig)
	_check(not dm.get_item_data("golden_wound_powder").is_empty(), "items.json loaded")
	_check(not dm.get_combat_rule("defend_stance", {}).is_empty(), "defend_stance in combat_rules.json")

	print("\n-- Layout & mouse filters --")
	_eq(hud.root.mouse_filter, Control.MOUSE_FILTER_IGNORE, "full-screen HUD root ignores the mouse")
	_eq(hud.tooltip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "tooltip ignores the mouse")
	_eq(hud.world_bar.mouse_filter, Control.MOUSE_FILTER_IGNORE, "world bar ignores the mouse")
	var vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var panels: Array[Control] = []
	for n in ["ProfilePanel", "SkillBar", "QuickPanel", "TurnOrder"]:
		panels.append(hud.root.get_node(n))
	var overlap := false
	var inside := true
	for i in panels.size():
		inside = inside and vp.encloses(panels[i].get_global_rect())
		for j in range(i + 1, panels.size()):
			if panels[i].get_global_rect().intersects(panels[j].get_global_rect()):
				overlap = true
	_check(inside, "all HUD panels inside the %dx%d viewport" % [vp.size.x, vp.size.y])
	_check(not overlap, "HUD panels don't overlap")
	var pl: Rect2 = panels[0].get_global_rect()
	var sb: Rect2 = panels[1].get_global_rect()
	var qp: Rect2 = panels[2].get_global_rect()
	var to: Rect2 = panels[3].get_global_rect()
	_check(pl.position.x < vp.size.x * 0.25 and pl.end.y > vp.size.y * 0.8, "profile panel bottom-left")
	_check(absf(sb.get_center().x - vp.size.x * 0.5) < 2.0 and sb.end.y > vp.size.y * 0.8, "skill bar bottom-center")
	_check(qp.end.x > vp.size.x * 0.9 and qp.end.y > vp.size.y * 0.8, "quick items + End Turn bottom-right")
	_check(absf(to.get_center().x - vp.size.x * 0.5) < 2.0 and to.position.y < vp.size.y * 0.2, "turn order top-center")

	print("\n-- Initial state (Swordsman's turn) --")
	_eq(hud.turn_chips.keys(), ["swordsman", "archer", "hero", "bandit"], "turn order chips in initiative order")
	_eq(hud.active_unit_id, "swordsman", "active unit highlighted in turn order")
	_eq(hud.name_label.text, "Swordsman", "profile shows active unit")
	_check(hud.hp_bar.value == 110 and hud.hp_bar.max_value == 110, "HP bar 110/110")
	_check(hud.qi_bar.value == 78 and hud.qi_bar.max_value == 78, "Qi bar 78/78")
	_eq(hud.get_button_title(hud.skill_buttons[0]), dm.get_skill_data("sword_1_vital_thrust")["name_th"], "slot 1 = class skill from DataManager")
	_check(hud.skill_buttons[2].disabled and hud.skill_buttons[4].disabled, "empty skill slots 3-5 disabled")
	_check(not hud.basic_button.disabled and not hud.defend_button.disabled and not hud.skill_buttons[0].disabled, "Q / 1 / R enabled")
	_check(not hud.end_turn_button.disabled, "End Turn enabled on player turn")
	_eq(hud.get_button_title(hud.item_buttons[0]), dm.get_item_data("golden_wound_powder")["name_th"], "quick slot shows item name")

	print("\n-- Tooltip --")
	await _hover(_center(hud.skill_buttons[0]))
	_check(hud.is_tooltip_visible() and "115%" in hud.tooltip_label.text, "hovering a skill shows its tooltip", hud.tooltip_label.text)
	await _hover(Vector2(vp.size.x * 0.5, vp.size.y * 0.45))
	_check(not hud.is_tooltip_visible(), "tooltip hides when the mouse leaves")

	print("\n-- Clicks: HUD buttons vs battlefield --")
	await _click(_center(hud.skill_buttons[0]))
	_check(scene.mode == scene.Mode.SKILL and scene.selected_skill_id == "sword_1_vital_thrust", "clicking skill 1 starts targeting")
	_eq(hud.targeting_skill_id, "sword_1_vital_thrust", "HUD highlights the selected skill")
	await _click(_center(hud.skill_buttons[0]))
	_check(scene.mode == scene.Mode.MOVE, "clicking the selected skill again cancels targeting")
	_eq(_cancelled, 1, "skill toggle emits EventBus.action_cancelled")

	print("\n-- Cancel action --")
	var field := Vector2(vp.size.x * 0.5, vp.size.y * 0.45)
	_check(not hud.cancel_panel.visible, "Cancel button hidden while not targeting")
	await _click(_center(hud.skill_buttons[0]))
	_check(hud.cancel_panel.visible and not hud.cancel_panel.get_global_rect().intersects(sb),
		"Cancel button appears above the skill bar while aiming")
	_check(not scene._target_cells.is_empty() and scene._move_cells.is_empty(), "aiming shows skill range, hides move cells")
	await _click(_center(hud.cancel_button))
	_check(scene.mode == scene.Mode.MOVE and scene.selected_skill_id == "", "Cancel button clears the selected skill")
	_check(not scene._move_cells.is_empty() and scene._target_cells.is_empty(), "...range highlight cleared, move cells back")
	_check(not hud.cancel_panel.visible and hud.targeting_skill_id == "", "...HUD back to normal, Cancel hidden")
	_eq(_cancelled, 2, "Cancel button emits action_cancelled")
	await _key(KEY_1)
	await _key(KEY_ESCAPE)
	_check(scene.mode == scene.Mode.MOVE and scene.selected_skill_id == "" and _cancelled == 3, "Esc (ui_cancel) cancels skill targeting")
	await _key(KEY_1)
	await _rclick(field)
	_check(scene.mode == scene.Mode.MOVE and scene.selected_skill_id == "" and _cancelled == 4, "short right-click cancels skill targeting")
	await _key(KEY_Q)
	var yaw_before: float = scene.cam._target_yaw
	await _rclick(field, 120.0)
	_check(scene.mode == scene.Mode.ATTACK and _cancelled == 4, "right-drag orbits the camera without cancelling")
	_check(absf(scene.cam._target_yaw - yaw_before) > 1.0, "...and the camera did rotate")
	await _rclick(field)
	_check(scene.mode == scene.Mode.MOVE and _cancelled == 5, "right-click cancels basic-attack targeting too")
	await _rclick(field)
	await _key(KEY_ESCAPE)
	_eq(_cancelled, 5, "nothing to cancel in move mode -> no signal")
	var dest := Vector2i(9, 10)
	await _click(cam3d.unproject_position(grid.grid_to_world(dest)))
	await _wait_idle(scene)
	_eq(sw.cell, dest, "click on the battlefield (outside HUD panels) moves the unit")
	_eq(tm.get_move_points(sw), 3, "move points spent")

	bandit.place_on_grid(grid, Vector2i(9, 9))
	CombatRules.refresh_engagement(grid)
	await _key(KEY_1)
	_check(scene.selected_skill_id == "sword_1_vital_thrust", "hotkey 1 selects skill 1")
	await _click(cam3d.unproject_position(grid.grid_to_world(bandit.cell) + Vector3.UP * 0.05))
	await _wait_idle(scene)
	_eq(sw.current_qi, 63, "skill spends Personal Qi (78 - 15)")
	_check(hud.qi_bar.value == 63 and "63" in (hud.qi_bar.get_node("Text") as Label).text, "Qi bar updates in real time")
	_check(bandit.current_hp < bandit.max_hp, "skill damaged the target")
	_check(hud.basic_button.disabled and hud.skill_buttons[0].disabled and hud.defend_button.disabled,
		"Q / skills / R lock after the action is used")
	_check(not hud.end_turn_button.disabled, "End Turn still available")

	print("\n-- End Turn button --")
	await _click(_center(hud.end_turn_button))
	for i in 120:
		await process_frame
		if tm.active_unit == hero:
			break
	_check(tm.active_unit == hero, "End Turn passes the turn (archer waits, then Hero)")
	_eq(hud.name_label.text, "Hero", "profile switches to the new active unit")
	_eq(hud.active_unit_id, "hero", "turn order highlight moves to Hero")
	_eq(hud.get_button_title(hud.skill_buttons[0]), dm.get_skill_data("novice_desperate_strike")["name_th"], "skill bar shows Hero's skills")
	_check(not hud.skill_buttons[0].disabled and not hud.skill_buttons[1].disabled, "Hero's skills enabled with 30 Qi")

	print("\n-- Qi / silence locking --")
	hero.try_spend_qi(25)
	await _frames(1)
	_check(hud.skill_buttons[0].disabled and hud.skill_buttons[1].disabled, "skills lock when current_qi < qi_cost (5 Qi)")
	_check(not hud.basic_button.disabled, "basic attack stays available without Qi")
	hud._show_skill_tooltip(0)
	_check("Qi ไม่พอ" in hud.tooltip_label.text, "tooltip explains the lock")
	hud._hide_tooltip()
	hero.restore_qi(25)
	await _frames(1)
	_check(not hud.skill_buttons[0].disabled, "skills unlock when Qi is restored")
	sp.apply_status(hero, "silence")
	await _frames(1)
	_check(hud.skill_buttons[0].disabled and hud.skill_buttons[1].disabled, "silence locks the skill bar")
	_check(hud.status_strip.get_child_count() >= 1, "status chip shown in profile")
	sp.remove_status(hero, "silence")
	await _frames(1)
	_check(not hud.skill_buttons[0].disabled, "skills unlock when silence ends")

	print("\n-- Quick items --")
	hero.apply_hp_delta(-40)
	sp.apply_status(hero, "bleed")
	await _frames(1)
	var hp_before := hero.current_hp
	await _click(_center(hud.item_buttons[0]))
	await _wait_idle(scene)
	_eq(hero.current_hp - hp_before, 35, "Golden Wound Powder heals 35 HP (items.json)")
	_check(not hero.has_status("bleed"), "...and cures bleed")
	_eq(int(scene.quick_slots[0]["count"]), 1, "item count decremented (2 -> 1)")
	_check("x1" in (hud.item_buttons[0].get_node("Lines/Cost") as Label).text, "slot shows remaining count")
	_check(hud.item_buttons[1].disabled and hud.skill_buttons[0].disabled, "using an item consumes the action")

	print("\n-- Panels, hotkeys, defend --")
	await _click(_center(hud.panel_buttons["Bag"]))
	await _click(_center(hud.panel_buttons["Manual"]))
	_eq(_panels_requested, ["Bag", "Manual"] as Array[String], "Bag / Manual buttons emit hud_panel_requested")
	await _key(KEY_ENTER)
	for i in 120:
		await process_frame
		if tm.active_unit == sw and tm.round_number == 2:
			break
	_check(tm.active_unit == sw and tm.round_number == 2, "Enter hotkey ends the turn; round 2 starts")
	await _key(KEY_R)
	_check(sw.buffs.has("parry_dmg_reduction") and not tm.can_act(sw), "R = defend stance: parry buff, action used")
	_check(hud.status_strip.get_child_count() >= 1, "buff chip shown")

	print("\n-- Hover world bar --")
	_hovered.clear()
	var head := cam3d.unproject_position(hero.global_position + Vector3.UP * 1.0)
	await _hover(head)
	_check(not _hovered.is_empty() and _hovered.back() == hero, "hovering a unit emits EventBus.unit_hovered")
	_check(hud.world_bar.visible and hud.world_bar_name.text == "Hero", "world bar shows hovered unit's name")
	_eq(hud.world_bar_hp.value, float(hero.current_hp), "world bar HP value")
	var bar_rect := hud.world_bar.get_global_rect()
	_check(bar_rect.end.y <= cam3d.unproject_position(hero.global_position).y, "world bar sits above the unit")
	await _hover(Vector2(vp.size.x * 0.5, 160))
	_check(not hud.world_bar.visible and _hovered.back() == null, "world bar hides when the mouse leaves")

	print("\n-- Self-target skill (wave step) --")
	await _key(KEY_ENTER)  # Swordsman (action used) -> Archer passes -> Hero
	for i in 120:
		await process_frame
		if tm.active_unit == hero:
			break
	await _key(KEY_ENTER)  # Hero -> Bandit passes -> Swordsman, round 3
	for i in 120:
		await process_frame
		if tm.active_unit == sw and tm.round_number == 3:
			break
	_check(tm.active_unit == sw and tm.round_number == 3, "round 3: Swordsman's turn")
	var qi0 := sw.current_qi
	var cancels0 := _cancelled
	await _click(_center(hud.skill_buttons[1]))
	await _wait_idle(scene)
	_eq(sw.current_qi, qi0 - int(dm.get_skill_data("sword_1_wave_step")["qi_cost"]), "wave step (range 0 / self) casts at once on click")
	_check(sw.buffs.has("ignore_opportunity_attack"), "...buff lands on the caster")
	_check(scene.mode == scene.Mode.MOVE and scene.selected_skill_id == "" and hud.targeting_mode == "move"
		and not hud.cancel_panel.visible, "...selection cleared, nothing left aiming")
	_check(not scene._move_cells.is_empty(), "...move cells shown again (movement not locked)")
	_eq(_cancelled, cancels0, "a cast is not reported as a cancel")
	bus.skill_selected.emit("sword_1_wave_step")  # action already used -> rejected
	await _wait_idle(scene)
	_check(scene.mode == scene.Mode.MOVE and scene.selected_skill_id == "" and not scene.busy,
		"rejected self skill leaves no stuck selection")
	var mp := tm.get_move_points(sw)
	var step_to: Vector2i = scene._move_cells.keys()[0]
	await _click(cam3d.unproject_position(grid.grid_to_world(step_to)))
	await _wait_idle(scene)
	_check(sw.cell == step_to and tm.get_move_points(sw) < mp, "unit can still walk after the self skill")

	print("\n-- HUD is read-only --")
	var src := FileAccess.get_file_as_string("res://scripts/ui/CombatHUD.gd")
	var mutators: Array[String] = ["apply_hp_delta", "try_spend_qi", "restore_qi(", "apply_status", "remove_status",
		"consume_action", "current_hp =", "current_qi =", "buffs[", "execute_"]
	var found: Array[String] = []
	for m in mutators:
		if m in src:
			found.append(m)
	_check(found.is_empty(), "CombatHUD.gd never mutates units / combat (EventBus only)", str(found))

	print("\n-- Battle end --")
	bandit.apply_hp_delta(-9999)
	archer.apply_hp_delta(-9999)
	tm.check_battle_over()
	await _frames(2)
	_check(hud.banner_label.visible and "VICTORY" in hud.banner_label.text, "victory banner shown")
	_check(hud.end_turn_button.disabled and hud.basic_button.disabled, "HUD locks after the battle")

	print("\n==== Sprint 4: %d passed, %d failed ====" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
