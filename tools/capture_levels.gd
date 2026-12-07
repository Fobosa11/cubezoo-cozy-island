extends SceneTree
## Temporary calibration capture for all eight stage-6 levels.
## godot --path . --script res://tools/capture_levels.gd

func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://levels_preview"))
	var save_manager: Node = root.get_node_or_null("SaveManager")
	if save_manager != null:
		save_manager.call("clear_save")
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
		gm.logic.cell_modifiers.clear()
		view.clear_modifiers()
		if config.season == "ЗИМА":
			var ice_rng := RandomNumberGenerator.new()
			ice_rng.seed = 700 + level_number
			for ice_cell: Vector2i in gm.logic.seed_ice(ice_rng, 3):
				view.set_cell_modifier(ice_cell, GridLogic.CellModifier.ICE)
		gm.logic.set_modifier(Vector2i(0, 0), GridLogic.CellModifier.BONUS)
		view.set_cell_modifier(Vector2i(0, 0), GridLogic.CellModifier.BONUS)
		gm.logic.boost_charge = 100
		gm.boost_changed.emit(100, false, false)
		gm.queue_changed.emit(1, 2)
		gm.score_changed.emit(0, 0)
		gm.level_progress_changed.emit(level_number, 0, config.target_score, 0, false)
		gm.hold_changed.emit(0, true)
		gm.undo_state_changed.emit(false)
		gm.state = GameManager.State.WAITING_INPUT
		gm.state_changed.emit(gm.state)
		await create_timer(5.0).timeout
		await RenderingServer.frame_post_draw
		var img: Image = root.get_texture().get_image()
		img.save_png("res://levels_preview/level_%d.png" % level_number)
		print("saved level ", level_number, " grid ", config.grid_size,
			" scale ", config.grid_scale, " zoom ", config.camera_size)
	if save_manager != null:
		save_manager.call("clear_save")
	quit(0)
