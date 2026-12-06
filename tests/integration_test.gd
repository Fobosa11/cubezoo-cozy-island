extends SceneTree
## Scene-level integration checks: animations, undo, tier 10 and soft reset all
## driven through the public GameManager API.

const MAIN_SCENE := "res://scenes/main.tscn"

var checks: int = 0
var failures: Array[String] = []

var scene: Node3D
var gm: GameManager
var view: GridView
var camera: CameraController


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	scene = packed.instantiate() as Node3D
	root.add_child(scene)
	await process_frame
	await process_frame
	await process_frame
	gm = scene.get_node("GameManager") as GameManager
	view = scene.get_node("GridView") as GridView
	camera = scene.get_node("Camera3D") as CameraController

	_check(gm != null and view != null, "main scene exposes GameManager and GridView")
	_check(gm.state == GameManager.State.WAITING_INPUT, "boots into WAITING_INPUT")
	_check(gm.current_tier >= 1 and gm.current_tier <= 3, "current tier is from base pool")
	_check(gm.next_tier >= 1 and gm.next_tier <= 3, "next tier is from base pool")
	_check(view.tiles.size() == 25, "view builds 25 tiles")
	_check(gm.logic.total_animals() == 0, "board starts empty")
	_check(scene.get_node_or_null("Diorama/IslandVisual") != null, "island diorama is instantiated")
	_check(not gm.hold_used, "hold starts available")

	await _test_preview_and_highlight()
	await _test_hold_basket()
	await _test_island_camera()
	await _test_single_merge_and_undo()
	await _test_three_step_cascade()
	await _test_tier_10()
	await _test_soft_reset_on_full_board()

	_print_summary()
	scene.queue_free()
	quit(0 if failures.is_empty() else 1)


func _test_preview_and_highlight() -> void:
	await _prepare_board({
		Vector2i(1, 2): 1,
		Vector2i(3, 2): 1,
	}, 1)
	gm.preview_hover(Vector2i(2, 2))
	await process_frame
	_check(view.preview_visible(), "hover spawns the translucent ghost animal")
	_check(view.preview_cell() == Vector2i(2, 2), "ghost sits on the hovered cell")
	_check(view.highlighted_cells().size() == 3, "merge preview highlights the whole group")
	_check(gm.logic.is_empty(Vector2i(2, 2)), "ghost preview does not place an animal")
	gm.clear_preview()
	await process_frame
	_check(not view.preview_visible(), "leaving the tile removes the ghost")
	_check(view.highlighted_cells().is_empty(), "leaving the tile clears merge highlights")


func _test_hold_basket() -> void:
	await _prepare_board({}, 3)
	gm.next_tier = 2
	gm.request_hold()
	_check(gm.hold_tier == 3, "holding the current pet fills the basket")
	_check(gm.current_tier == 2, "empty basket draws the queued pet")
	_check(gm.hold_used, "hold is consumed for this turn")
	var current_before: int = gm.current_tier
	gm.request_hold()
	_check(gm.current_tier == current_before, "hold cannot be used twice before placing")

	gm.request_place(Vector2i(2, 2))
	await _wait_for_idle()
	_check(not gm.hold_used, "placing a pet unlocks the basket again")
	_check(gm.hold_tier == 3, "the stored pet survives a placement")
	gm.request_hold()
	_check(gm.current_tier == 3, "basket swaps the stored pet back in")
	_check(gm.hold_tier != 0, "basket receives the previous current pet")


func _test_island_camera() -> void:
	camera.set_explore(true)
	await create_timer(0.6).timeout
	_check(camera.exploring, "island mode toggles on")
	_check(absf(camera.size - 16.0) < 0.2, "island mode zooms out to size 16")
	_check(gm.input_locked, "board input is locked while inspecting")
	_check(not view.input_enabled, "tile input is disabled while inspecting")
	camera.set_explore(false)
	await create_timer(0.6).timeout
	_check(not camera.exploring, "island mode toggles off")
	_check(absf(camera.size - CameraController.GAME_SIZE) < 0.2, "game framing is restored")
	_check(not gm.input_locked, "board input is restored after inspection")
	await process_frame


func _test_single_merge_and_undo() -> void:
	await _prepare_board({
		Vector2i(1, 2): 1,
		Vector2i(3, 2): 1,
	}, 1)
	gm.request_place(Vector2i(2, 2))
	await _wait_for_idle()
	_check(gm.logic.score == 30, "runtime single merge scores 30")
	_check(gm.logic.get_tier(Vector2i(2, 2)) == 2, "runtime merge leaves tier 2")
	_check(view.get_animal(Vector2i(2, 2)) != null, "runtime merge spawns visible tier 2")
	_check(view.get_animal(Vector2i(1, 2)) == null, "consumed left animal was removed")
	_check(gm.undo_available, "undo becomes available after a turn")

	gm.request_undo()
	await _wait_for_idle()
	_check(gm.logic.score == 0, "undo restores score")
	_check(gm.logic.get_tier(Vector2i(2, 2)) == 0, "undo empties the merge anchor")
	_check(gm.logic.get_tier(Vector2i(1, 2)) == 1, "undo restores left animal")
	_check(gm.logic.get_tier(Vector2i(3, 2)) == 1, "undo restores right animal")
	_check(view.get_animal(Vector2i(1, 2)) != null, "undo restores the visible left animal")
	_check(not gm.undo_available, "undo is consumed once")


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
	_check(gm.logic.score == 705, "runtime three-step cascade scores 705")
	_check(gm.logic.get_tier(Vector2i(2, 2)) == 4, "runtime cascade ends at tier 4")
	_check(gm.logic.total_animals() == 1, "runtime cascade consumes every group")
	_check(view.get_animal(Vector2i(2, 2)) != null, "runtime cascade shows final tier 4")


func _test_tier_10() -> void:
	await _prepare_board({
		Vector2i(2, 1): 10,
		Vector2i(1, 2): 10,
	}, 10)
	gm.request_place(Vector2i(2, 2))
	await _wait_for_idle()
	_check(gm.logic.score == 350000, "runtime tier 10 grants 350000 total")
	_check(gm.logic.get_tier(Vector2i(2, 2)) == 0, "runtime tier 10 leaves anchor empty")
	_check(view.get_animal(Vector2i(2, 2)) == null, "runtime tier 10 removes visible lion")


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
	_check(view.animals.is_empty(), "soft reset removes all visible animals")
	_check(gm.logic.score == 730, "soft reset awards all remaining base scores (got %d)" % gm.logic.score)
	_check(gm.state == GameManager.State.WAITING_INPUT, "soft reset returns control to the player")
	_check(gm.current_tier >= 1 and gm.current_tier <= 3, "soft reset rolls a fresh base pet")


func _prepare_board(cells: Dictionary, current: int) -> void:
	gm.state = GameManager.State.RESOLVING
	gm.logic.reset()
	view.clear_board()
	await process_frame
	for value: Variant in cells.keys():
		var cell: Vector2i = value
		var tier: int = int(cells[value])
		gm.logic.set_tier(cell, tier)
		await view.spawn_animal(cell, tier, false)
	gm.logic.score = 0
	gm.current_tier = current
	gm.next_tier = 1
	gm.undo_available = false
	gm.hold_tier = 0
	gm.hold_used = false
	gm.previous_grid_state.clear()
	gm.previous_score = 0
	gm.state = GameManager.State.WAITING_INPUT
	gm.score_changed.emit(0, 0)
	gm.queue_changed.emit(current, 1)
	gm.hold_changed.emit(0, true)
	gm.undo_state_changed.emit(false)
	gm.state_changed.emit(gm.state)
	await process_frame


func _wait_for_idle(timeout_seconds: float = 8.0) -> void:
	var started: int = Time.get_ticks_msec()
	var timeout_ms: int = int(timeout_seconds * 1000.0)
	while gm.state != GameManager.State.WAITING_INPUT:
		if Time.get_ticks_msec() - started > timeout_ms:
			_check(false, "timed out waiting for GameManager to become idle")
			return
		await process_frame
	await process_frame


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
