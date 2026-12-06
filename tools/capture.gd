extends SceneTree
## Renders the game to a PNG without needing a human at the keyboard.
## Run windowed (not --headless):
##   godot --path . --script res://tools/capture.gd

var _scene: Node


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var explore: bool = OS.get_cmdline_user_args().has("explore")
	_scene = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_scene)
	await process_frame
	await process_frame
	await process_frame
	await create_timer(0.35).timeout
	await _populate_demo_board()
	if explore:
		var camera: CameraController = _scene.get_node("Camera3D") as CameraController
		camera.set_explore(true)
		await create_timer(0.9).timeout
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = "res://screenshot_island.png" if explore else "res://screenshot.png"
	var error: Error = image.save_png(path)
	if error == OK:
		print("Saved screenshot to ", ProjectSettings.globalize_path(path), " (", image.get_width(), "x", image.get_height(), ")")
	else:
		printerr("Could not save screenshot: ", error_string(error))
	quit(0 if error == OK else 1)


func _populate_demo_board() -> void:
	var gm: GameManager = _scene.get_node("GameManager") as GameManager
	var view: GridView = _scene.get_node("GridView") as GridView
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
	gm.logic.score = 24680
	gm.current_tier = 1
	gm.next_tier = 2
	gm.undo_available = true
	gm.state = GameManager.State.WAITING_INPUT
	gm.score_changed.emit(gm.logic.score, 0)
	gm.queue_changed.emit(gm.current_tier, gm.next_tier)
	gm.state_changed.emit(gm.state)
	gm.undo_state_changed.emit(true)
	gm.hold_used = false
	gm.hold_tier = 3
	gm.hold_changed.emit(3, true)
