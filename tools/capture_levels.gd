extends SceneTree
## Temporary calibration capture for all eight stage-6 levels.
## godot --path . --script res://tools/capture_levels.gd

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://levels_preview"))
	var scene: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node
	root.add_child(scene)
	await process_frame
	await process_frame
	await process_frame
	var gm: GameManager = scene.get_node("GameManager") as GameManager
	var view: GridView = scene.get_node("GameView/SubViewport/GridView") as GridView
	var levels: LevelsConfig = LevelsConfig.create_default()
	for level_number: int in range(1, 9):
		var config: LevelConfig = levels.get_level(level_number)
		gm.state = GameManager.State.RESOLVING
		gm.current_level = level_number
		gm.current_level_config = config
		gm.logic.init_grid(config.grid_size)
		gm.logic.score = 0
		gm.total_score = 0
		gm.current_tier = 1
		gm.next_tier = 2
		gm.hold_tier = 0
		gm.hold_used = false
		gm.undo_available = false
		view.clear_board()
		gm.level_changed.emit(config, false)
		view.build_grid(config.grid_size)
		view.apply_calibration(config.grid_scale)
		view.apply_tile_theme(config.tile_top_color, config.tile_base_color)
		gm.queue_changed.emit(1, 2)
		gm.score_changed.emit(0, 0)
		gm.level_progress_changed.emit(level_number, 0, config.target_score, 0, false)
		gm.hold_changed.emit(0, true)
		gm.undo_state_changed.emit(false)
		gm.state = GameManager.State.WAITING_INPUT
		gm.state_changed.emit(gm.state)
		await create_timer(0.85).timeout
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_png("res://levels_preview/level_%d.png" % level_number)
		print("saved level ", level_number, " grid ", config.grid_size,
			" scale ", config.grid_scale, " zoom ", config.camera_size)
	quit(0)
