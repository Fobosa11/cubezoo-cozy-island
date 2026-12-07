extends SceneTree
## Scene-level integration checks for stage 6: 2.5D view, levels, autosave,
## undo, hold, cascades and soft reset.

const MAIN_SCENE := "res://scenes/main.tscn"

var checks: int = 0
var failures: Array[String] = []

var scene: Node
var gm: GameManager
var view: GridView
var camera: CameraController
var levels: LevelsConfig
var save_manager: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	save_manager = root.get_node_or_null("SaveManager")
	if save_manager != null:
		save_manager.call("clear_save")
	scene = _instantiate_main()
	root.add_child(scene)
	await process_frame
	await process_frame
	await process_frame
	gm = scene.get_node("GameManager") as GameManager
	view = scene.get_node("GameView/SubViewport/GridView") as GridView
	camera = scene.get_node("GameView/SubViewport/Camera3D") as CameraController
	levels = LevelsConfig.create_default()

	_check(gm != null and view != null, "main scene exposes GameManager and GridView")
	_check(gm.state == GameManager.State.WAITING_INPUT, "boots into WAITING_INPUT")
	_check(gm.current_level == 1, "new game starts at level 1")
	_check(gm.logic.size == 5, "level 1 uses a 5x5 board")
	_check(view.tiles.size() == 25, "view builds 25 tiles")
	_check(gm.logic.total_animals() == 0, "board starts empty")
	_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "camera stays orthographic")
	_check(scene.get_node("BackgroundLayer").current_level == 1, "background layer shows level 1")
	_check(not gm.hold_used, "hold starts available")

	await _test_preview_and_highlight()
	await _test_hold_basket()
	await _test_wind_shift()
	await _test_bonus_merge()
	await _test_boost_purchase()
	await _test_winter_ice()
	await _test_single_merge_undo_and_autosave()
	await _test_three_step_cascade()
	await _test_tier_10()
	await _test_soft_reset_on_full_board()
	await _test_level_advance_to_6x6()
	await _test_save_restore_new_scene()

	if save_manager != null:
		save_manager.call("clear_save")
	if scene != null:
		scene.queue_free()
	await process_frame
	_print_summary()
	quit(0 if failures.is_empty() else 1)


func _test_preview_and_highlight() -> void:
	await _prepare_board({
		Vector2i(1, 2): 1,
		Vector2i(3, 2): 1,
	}, 1)
	gm.preview_hover(Vector2i(2, 2))
	await process_frame
	_check(view.preview_visible(), "hover spawns the translucent ghost")
	_check(view.highlighted_cells().size() == 3, "merge preview highlights the whole group")
	_check(gm.logic.is_empty(Vector2i(2, 2)), "ghost preview never mutates the board")
	gm.clear_preview()
	await process_frame
	_check(not view.preview_visible(), "leaving clears the ghost")


func _test_hold_basket() -> void:
	await _prepare_board({}, 3)
	gm.next_tier = 2
	gm.request_hold()
	_check(gm.hold_tier == 3, "basket stores the current pet")
	_check(gm.current_tier == 2, "empty basket draws the queued pet")
	_check(gm.hold_used, "hold is consumed for the turn")
	var saved_hold: Dictionary = save_manager.call("load_game") as Dictionary
	_check(saved_hold.has("can_hold") and not bool(saved_hold["can_hold"]),
		"hold action triggers an autosave")
	gm.request_place(Vector2i(2, 2))
	await _wait_for_idle()
	_check(not gm.hold_used, "placing unlocks the basket")
	gm.request_hold()
	_check(gm.current_tier == 3, "basket swaps the stored pet back in")


func _test_wind_shift() -> void:
	await _prepare_board({
		Vector2i(0, 0): 1,
		Vector2i(3, 0): 2,
	}, 1, 100)
	gm.request_place(Vector2i(0, 0))
	_check(gm.selected_cell == Vector2i(0, 0), "tap on a pet selects it for the wind")
	_check(not gm.undo_available, "selection alone does not create an undo step")
	gm.request_shift(Vector2i.RIGHT)
	await _wait_for_idle()
	_check(gm.logic.get_tier(Vector2i(1, 0)) == 1, "wind moves only the selected animal")
	_check(gm.logic.get_tier(Vector2i(3, 0)) == 2, "wind leaves other animals untouched")
	_check(gm.logic.boost_charge == 0, "wind consumes its full charge")
	_check(gm.selected_cell.x < 0, "wind clears the selection")
	_check(gm.undo_available, "wind is undoable")
	_check(view.get_animal(Vector2i(1, 0)) != null, "wind animates the visible animal")
	var saved: Dictionary = save_manager.call("load_game") as Dictionary
	_check(int(saved.get("boost_charge", -1)) == 0, "wind autosaves boost charge")
	gm.request_undo()
	await _wait_for_idle()
	_check(gm.logic.get_tier(Vector2i(0, 0)) == 1, "undo restores the pre-wind position")
	_check(gm.logic.get_tier(Vector2i(3, 0)) == 2, "undo leaves the other animal in place")
	_check(gm.logic.boost_charge == 100, "undo restores boost charge")


func _test_bonus_merge() -> void:
	await _prepare_board({
		Vector2i(1, 2): 1,
		Vector2i(3, 2): 1,
	}, 1)
	gm.logic.set_modifier(Vector2i(1, 2), GridLogic.CellModifier.BONUS)
	view.set_cell_modifier(Vector2i(1, 2), GridLogic.CellModifier.BONUS)
	gm.request_place(Vector2i(2, 2))
	await _wait_for_idle()
	_check(gm.total_score == 60, "bonus merge doubles the total points")
	_check(gm.logic.boost_charge == 65, "bonus merge grants 65% boost charge")
	_check(gm.logic.get_modifier(Vector2i(1, 2)) == GridLogic.CellModifier.NONE,
		"bonus modifier is removed on merge")
	var saved: Dictionary = save_manager.call("load_game") as Dictionary
	_check(int(saved.get("boost_charge", -1)) == 65, "bonus charge is autosaved")


func _test_boost_purchase() -> void:
	await _prepare_board({}, 1)
	gm.total_score = 1000
	gm.logic.boost_charge = 0
	gm.boost_changed.emit(0, false, true)
	gm.request_charge_booster()
	_check(gm.logic.boost_charge == 100, "instant charge fills the wind gauge")
	_check(gm.total_score == 500, "instant charge costs 500 comfort points")
	var saved: Dictionary = save_manager.call("load_game") as Dictionary
	_check(int(saved.get("boost_charge", 0)) == 100, "purchased charge is autosaved")


func _test_winter_ice() -> void:
	gm.current_level = 4
	gm.current_level_config = levels.get_level(4)
	gm.state = GameManager.State.WAITING_INPUT
	gm.logic.init_grid(6)
	view.build_grid(6)
	view.clear_modifiers()
	gm._seed_winter_ice()
	await process_frame
	var ice_count: int = gm.logic.count_modifier(GridLogic.CellModifier.ICE)
	_check(ice_count >= 2 and ice_count <= 3, "winter level seeds 2-3 ice cells")
	var ice_visuals: int = 0
	for value: Variant in gm.logic.cell_modifiers.keys():
		var cell: Vector2i = value as Vector2i
		var tile: GridTile = view.tiles.get(cell) as GridTile
		if tile != null and tile.modifier == GridLogic.CellModifier.ICE:
			ice_visuals += 1
	_check(ice_visuals == ice_count, "ice cells have visible frosted rims")

	gm.current_level = 1
	gm.current_level_config = levels.get_level(1)
	await _prepare_board({}, 1)


func _test_single_merge_undo_and_autosave() -> void:
	await _prepare_board({
		Vector2i(1, 2): 1,
		Vector2i(3, 2): 1,
	}, 1)
	gm.request_place(Vector2i(2, 2))
	await _wait_for_idle()
	_check(gm.logic.score == 30, "single merge adds 30 level points")
	_check(gm.total_score == 30, "single merge adds 30 total points")
	_check(gm.logic.get_tier(Vector2i(2, 2)) == 2, "single merge leaves tier 2")
	_check(view.get_animal(Vector2i(2, 2)) != null, "single merge shows tier 2")
	var saved: Dictionary = save_manager.call("load_game") as Dictionary
	_check(not saved.is_empty(), "completed turn writes savegame.json")
	_check(int(saved.get("grid_size", 0)) == 5, "autosave stores the 5x5 size")
	_check(int(saved.get("level_score", 0)) == 30, "autosave stores level score")
	_check(int(saved.get("total_score", 0)) == 30, "autosave stores total score")
	_check(not (saved.get("undo_snapshot", {}) as Dictionary).is_empty(),
		"autosave stores the undo snapshot")

	gm.request_undo()
	await _wait_for_idle()
	_check(gm.logic.score == 0 and gm.total_score == 0, "undo restores both scores")
	_check(gm.logic.get_tier(Vector2i(1, 2)) == 1, "undo restores consumed animals")
	_check(not gm.undo_available, "undo is consumed once")
	var saved_after: Dictionary = save_manager.call("load_game") as Dictionary
	_check(int(saved_after.get("level_score", -1)) == 0, "undo autosaves the restored score")


func _test_three_step_cascade() -> void:
	await _prepare_board({
		Vector2i(2, 1): 1,
		Vector2i(1, 1): 1,
		Vector2i(1, 2): 2,
		Vector2i(3, 2): 2,
		Vector2i(2, 3): 3,
		Vector2i(3, 3): 3,
	}, 1)
	gm.request_place(Vector2i(2, 2))
	await _wait_for_idle()
	_check(gm.logic.score == 705, "three-step cascade scores 705")
	_check(gm.total_score == 705, "cascade points reach the total score")
	_check(gm.logic.get_tier(Vector2i(2, 2)) == 4, "cascade ends with tier 4")
	_check(view.get_animal(Vector2i(2, 2)) != null, "cascade shows the final animal")


func _test_tier_10() -> void:
	await _prepare_board({
		Vector2i(2, 1): 10,
		Vector2i(1, 2): 10,
	}, 10)
	gm.request_place(Vector2i(2, 2))
	await _wait_for_idle()
	_check(gm.logic.score == 350000, "tier 10 merge grants 350000 level points")
	_check(gm.logic.get_tier(Vector2i(2, 2)) == 0, "tier 10 leaves the anchor empty")
	_check(view.get_animal(Vector2i(2, 2)) == null, "tier 10 removes the visible lion")


func _test_soft_reset_on_full_board() -> void:
	var cells: Dictionary = {}
	for y: int in 5:
		for x: int in 5:
			var cell := Vector2i(x, y)
			if cell != Vector2i(4, 4):
				cells[cell] = 2
	await _prepare_board(cells, 1)
	gm.request_place(Vector2i(4, 4))
	await _wait_for_idle()
	_check(gm.logic.total_animals() == 0, "soft reset empties the logic board")
	_check(view.animals.is_empty(), "soft reset removes visible animals")
	_check(gm.logic.score == 730, "soft reset keeps the level bonus")
	_check(gm.total_score == 730, "soft reset adds the bonus to total score")
	_check(gm.state == GameManager.State.WAITING_INPUT, "soft reset returns control")


func _test_level_advance_to_6x6() -> void:
	gm.current_level = 2
	gm.current_level_config = levels.get_level(2)
	gm.logic.init_grid(5)
	gm.logic.score = 7500
	gm.total_score = 9000
	gm.state = GameManager.State.WAITING_INPUT
	gm.score_changed.emit(gm.total_score, 0)
	gm.level_progress_changed.emit(2, 7500, 7500, 9000, true)
	_check(gm.can_advance_level(), "filled progress unlocks the next level")
	gm.request_next_level()
	await _wait_for_idle()
	_check(gm.current_level == 3, "next-level button advances to level 3")
	_check(gm.logic.size == 6, "level 3 switches the logic grid to 6x6")
	_check(view.grid_size == 6, "view rebuilds a 6x6 grid")
	_check(view.tiles.size() == 36, "6x6 view contains 36 click tiles")
	_check(gm.logic.score == 0, "level score resets on the new level")
	_check(gm.total_score >= 9000, "total score carries across levels")
	_check(scene.get_node("BackgroundLayer").current_level == 3, "background cross-fades to level 3")
	var saved: Dictionary = save_manager.call("load_game") as Dictionary
	_check(int(saved.get("current_level", 0)) == 3, "level transition autosaves the new level")
	_check(int(saved.get("grid_size", 0)) == 6, "level transition autosaves 6x6")


func _test_save_restore_new_scene() -> void:
	await process_frame
	gm.logic.boost_charge = 55
	gm.logic.set_modifier(Vector2i(0, 0), GridLogic.CellModifier.BONUS)
	gm.boost_changed.emit(55, false, true)
	gm.request_place(Vector2i(5, 5))
	await _wait_for_idle()
	var expected_tier: int = gm.logic.get_tier(Vector2i(5, 5))
	var expected_total: int = gm.total_score
	_check(expected_tier > 0, "a pet is placed before restart")

	var restored: Node = _instantiate_main()
	root.add_child(restored)
	await process_frame
	await process_frame
	await process_frame
	var gm2: GameManager = restored.get_node("GameManager") as GameManager
	var view2: GridView = restored.get_node("GameView/SubViewport/GridView") as GridView
	_check(gm2.current_level == 3, "restart restores the current level")
	_check(gm2.logic.size == 6, "restart restores the 6x6 board")
	_check(gm2.total_score == expected_total, "restart restores total score")
	_check(gm2.logic.get_tier(Vector2i(5, 5)) == expected_tier,
		"restart restores the exact pet on its cell")
	_check(view2.get_animal(Vector2i(5, 5)) != null,
		"restart restores the visible animal without a drop animation")
	_check(restored.get_node("BackgroundLayer").current_level == 3,
		"restart restores the level background")
	_check(gm2.logic.boost_charge == 55, "restart restores boost charge")
	_check(gm2.logic.get_modifier(Vector2i(0, 0)) == GridLogic.CellModifier.BONUS,
		"restart restores cell modifiers")
	_check((view2.tiles[Vector2i(0, 0)] as GridTile).modifier == GridLogic.CellModifier.BONUS,
		"restart restores modifier visuals")
	_check(gm2.undo_available, "restart restores the undo snapshot")
	gm2.request_undo()
	await _wait_for_other_idle(gm2)
	_check(gm2.logic.total_animals() == 0, "undo after restart restores the previous board")
	_check(gm2.logic.boost_charge == 55, "undo after restart restores boost charge")
	_check(gm2.logic.get_modifier(Vector2i(0, 0)) == GridLogic.CellModifier.BONUS,
		"undo after restart restores the bonus modifier")
	gm2.request_reset_progress()
	await _wait_for_other_idle(gm2)
	_check(gm2.current_level == 1, "reset progress returns to level 1")
	_check(gm2.logic.size == 5, "reset progress rebuilds the 5x5 grid")
	_check(gm2.total_score == 0, "reset progress clears the total score")
	_check(gm2.logic.total_animals() == 0, "reset progress clears the board")
	_check(gm2.logic.boost_charge == 0, "reset progress clears boost charge")
	var reset_save: Dictionary = save_manager.call("load_game") as Dictionary
	_check(int(reset_save.get("current_level", 0)) == 1, "reset progress overwrites the save slot")
	restored.queue_free()
	await process_frame


func _prepare_board(cells: Dictionary, current: int, boost: int = 0) -> void:
	gm.state = GameManager.State.RESOLVING
	gm.clear_preview()
	gm.logic.init_grid(gm.current_level_config.grid_size)
	view.build_grid(gm.logic.size)
	view.clear_board()
	view.clear_modifiers()
	await process_frame
	for value: Variant in cells.keys():
		var cell: Vector2i = value
		var tier: int = int(cells[value])
		gm.logic.set_tier(cell, tier)
		await view.spawn_animal(cell, tier, false)
	gm.logic.score = 0
	gm.logic.boost_charge = boost
	gm.total_score = 0
	gm.current_tier = current
	gm.next_tier = 1
	gm.hold_tier = 0
	gm.hold_used = false
	gm.undo_available = false
	gm.previous_grid_state.clear()
	gm.previous_cell_modifiers.clear()
	gm.previous_grid_size = 5
	gm.previous_score = 0
	gm.previous_total_score = 0
	gm.previous_boost_charge = 0
	gm.previous_turn_count = 0
	gm.state = GameManager.State.WAITING_INPUT
	gm.score_changed.emit(0, 0)
	gm.level_progress_changed.emit(gm.current_level, 0,
		gm.current_level_config.target_score, 0, false)
	gm.queue_changed.emit(current, 1)
	gm.hold_changed.emit(0, true)
	gm.undo_state_changed.emit(false)
	gm.boost_changed.emit(boost, boost >= 100, boost < 100)
	gm.state_changed.emit(gm.state)
	await process_frame


func _wait_for_idle(timeout_seconds: float = 12.0) -> void:
	await _wait_for_other_idle(gm, timeout_seconds)


func _wait_for_other_idle(manager: GameManager, timeout_seconds: float = 12.0) -> void:
	var started: int = Time.get_ticks_msec()
	var timeout_ms: int = int(timeout_seconds * 1000.0)
	while manager.state != GameManager.State.WAITING_INPUT:
		if Time.get_ticks_msec() - started > timeout_ms:
			_check(false, "timed out waiting for GameManager to become idle")
			return
		await process_frame
	await process_frame


func _instantiate_main() -> Node:
	return (load(MAIN_SCENE) as PackedScene).instantiate() as Node


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  PASS  ", label)
	else:
		failures.append(label)
		print("  FAIL  ", label)


func _print_summary() -> void:
	print("")
	print("================================================")
	print("CubeZoo integration tests: %d checks, %d failure(s)" % [checks, failures.size()])
	if not failures.is_empty():
		for failure: String in failures:
			print("  FAILED: ", failure)
		print("RESULT: FAIL")
	else:
		print("RESULT: PASS")
	print("================================================")
