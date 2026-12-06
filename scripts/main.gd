extends Node3D
## Composition root: wires the pure board logic, the island diorama, the
## inspect camera and the HUD together.

@onready var camera: CameraController = $Camera3D
@onready var diorama: DioramaController = $Diorama
@onready var grid_view: GridView = $GridView
@onready var game_manager: GameManager = $GameManager
@onready var ui: UIController = $UI


func _ready() -> void:
	_wire_signals()
	var table: AnimalTierTable = load("res://data/animal_tiers.tres") as AnimalTierTable
	grid_view.tier_table = table
	ui.setup(table)
	game_manager.configure(grid_view)
	_play_intro()


func _wire_signals() -> void:
	grid_view.cell_pressed.connect(game_manager.request_place)
	ui.undo_requested.connect(game_manager.request_undo)
	ui.hold_requested.connect(game_manager.request_hold)
	ui.island_requested.connect(_on_island_requested)
	camera.explore_mode_changed.connect(_on_explore_mode_changed)

	game_manager.score_changed.connect(ui.set_score)
	game_manager.queue_changed.connect(ui.set_queue)
	game_manager.state_changed.connect(ui.set_state)
	game_manager.combo_announced.connect(ui.show_combo)
	game_manager.soft_reset_started.connect(ui.show_soft_reset)
	game_manager.soft_reset_finished.connect(ui.hide_soft_reset)
	game_manager.undo_state_changed.connect(ui.set_undo_available)
	game_manager.hold_changed.connect(ui.set_hold)


func _on_island_requested() -> void:
	camera.toggle_explore()


func _on_explore_mode_changed(exploring: bool) -> void:
	game_manager.set_input_locked(exploring)
	ui.set_explore_state(exploring)


func _play_intro() -> void:
	diorama.scale = Vector3(0.94, 0.94, 0.94)
	var island_tween: Tween = create_tween()
	island_tween.tween_property(diorama, "scale", Vector3.ONE, 0.7) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	grid_view.scale = Vector3(0.86, 0.86, 0.86)
	var board_tween: Tween = create_tween()
	board_tween.tween_property(grid_view, "scale", Vector3.ONE, 0.55) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
