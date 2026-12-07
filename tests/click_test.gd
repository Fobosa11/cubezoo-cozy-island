extends SceneTree


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var save_manager: Node = root.get_node_or_null("SaveManager")
	if save_manager != null:
		save_manager.call("clear_save")
	var scene: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node
	root.add_child(scene)
	await process_frame
	await process_frame
	await physics_frame
	var gm: GameManager = scene.get_node("GameManager") as GameManager
	var view: GridView = scene.get_node("GameView/SubViewport/GridView") as GridView
	var camera: Camera3D = scene.get_node("GameView/SubViewport/Camera3D") as Camera3D
	var game_view: SubViewportContainer = scene.get_node("GameView") as SubViewportContainer
	print("game_view size=", game_view.size, " pos=", game_view.position,
		" filter=", game_view.mouse_filter, " visible=", game_view.visible)
	gm.current_tier = 1
	gm.next_tier = 2
	gm.state = GameManager.State.WAITING_INPUT
	gm.state_changed.emit(gm.state)
	gm.queue_changed.emit(1, 2)
	await process_frame

	var target: Vector2i = Vector2i(2, 2)
	var tile: GridTile = view.tiles[target] as GridTile
	var world: Vector3 = tile.global_position + Vector3(0, 0.1, 0)
	var logical: Vector2 = camera.unproject_position(world)
	var screen: Vector2 = root.get_final_transform() * logical
	print("Viewport size=", root.size, " logical=", logical, " screen=", screen, " world=", world)
	var motion := InputEventMouseMotion.new()
	motion.position = screen
	root.push_input(motion)
	await process_frame
	print("hovered=", root.gui_get_hovered_control())
	await physics_frame
	await process_frame

	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = screen
	root.push_input(down)
	await physics_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = screen
	root.push_input(up)
	for i: int in 90:
		await process_frame
		if gm.state == GameManager.State.WAITING_INPUT and gm.logic.get_tier(target) == 1:
			break
	print("tier at ", target, " = ", gm.logic.get_tier(target),
		" state=", gm.state_name(), " animals=", view.animals.size())
	var passed: bool = gm.logic.get_tier(target) == 1
	if save_manager != null:
		save_manager.call("clear_save")
	quit(0 if passed else 1)
