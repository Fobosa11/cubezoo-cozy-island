extends SceneTree
## Renders a demo board to screenshot.png.
## Run windowed: godot --path . --script res://tools/capture.gd

var _scene: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var save_manager: Node = root.get_node_or_null("SaveManager")
	if save_manager != null:
		save_manager.call("clear_save")
	_scene = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await process_frame
	await process_frame
	await process_frame
	await create_timer(0.35).timeout
	await _populate_demo_board()
	await create_timer(2.2).timeout
	var view: GridView = _scene.get_node("GameView/SubViewport/GridView") as GridView
	view.set_input_enabled(false)
	view.clear_preview()
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = "res://screenshot.png"
	var error: Error = image.save_png(path)
	if error == OK:
		print("Saved screenshot to ", ProjectSettings.globalize_path(path), " (", image.get_width(), "x", image.get_height(), ")")
	else:
		printerr("Could not save screenshot: ", error_string(error))
	if save_manager != null:
		save_manager.call("clear_save")
	quit(0 if error == OK else 1)


func _populate_demo_board() -> void:
	var gm: GameManager = _scene.get_node("GameManager") as GameManager
	var view: GridView = _scene.get_node("GameView/SubViewport/GridView") as GridView
	gm.logic.reset()
	var layout: Array[Array] = [
		[1, 1, 2, 3, 4],
		[1, 2, 3, 4, 5],
		[0, 3, 4, 5, 6],
		[2, 0, 5, 6, 7],
		[10, 9, 0, 7, 8],
	]
	for y: int in 5:
		for x: int in 5:
			var tier: int = int(layout[y][x])
			if tier > 0:
				gm.logic.set_tier(Vector2i(x, y), tier)
				await view.spawn_animal(Vector2i(x, y), tier, false)
	gm.logic.score = 2500
	gm.total_score = 24680
	gm.current_tier = 1
	gm.next_tier = 2
	gm.undo_available = true
	gm.state = GameManager.State.WAITING_INPUT
	gm.score_changed.emit(gm.total_score, 0)
	gm.level_progress_changed.emit(1, gm.logic.score, 2500, gm.total_score, true)
	gm.queue_changed.emit(gm.current_tier, gm.next_tier)
	gm.state_changed.emit(gm.state)
	gm.undo_state_changed.emit(true)
	gm.hold_used = false
	gm.hold_tier = 3
	gm.logic.cell_modifiers.clear()
	view.clear_modifiers()
	gm.logic.set_modifier(Vector2i(2, 4), GridLogic.CellModifier.BONUS)
	view.set_cell_modifier(Vector2i(2, 4), GridLogic.CellModifier.BONUS)
	gm.hold_changed.emit(3, true)
	gm.logic.boost_charge = 100
	gm.selected_cell = Vector2i(2, 2)
	view.set_wind_selection(Vector2i(2, 2))
	gm.wind_selection_changed.emit(true)
	gm.boost_changed.emit(100, true, false)
