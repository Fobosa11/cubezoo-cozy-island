extends Node
## Stage 6 composition root. The 3D board lives in a transparent SubViewport
## between the painted location art and the HUD.

@onready var background: BackgroundLayer = $BackgroundLayer
@onready var game_view: SubViewportContainer = $GameView
@onready var viewport: SubViewport = $GameView/SubViewport
@onready var world_environment: WorldEnvironment = $GameView/SubViewport/WorldEnvironment
@onready var camera: CameraController = $GameView/SubViewport/Camera3D
@onready var grid_view: GridView = $GameView/SubViewport/GridView
@onready var game_manager: GameManager = $GameManager
@onready var ui: UIController = $UI
@onready var weather: WeatherEffects = $WeatherLayer

var levels: LevelsConfig

var _calibrating: bool = false
var _cal_layer: CanvasLayer
var _cal_label: Label
var _cal_scale: float = 1.0
var _cal_offset: Vector2 = Vector2.ZERO
var _cal_zoom: float = 9.8
var _current_level: int = 1


func _ready() -> void:
	levels = LevelsConfig.create_default()
	_build_environment()
	_build_calibration_overlay()
	_wire_signals()

	_current_level = 1

	var table: AnimalTierTable = load("res://data/animal_tiers.tres") as AnimalTierTable
	grid_view.tier_table = table
	ui.setup(table)
	game_manager.configure(grid_view, levels)
	var audio: Node = get_node_or_null("/root/AudioManager")
	if audio != null:
		ui.set_sound_muted(bool(audio.call("is_muted")))


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#FFF8EE")
	environment.ambient_light_energy = 0.45
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 1.2
	environment.glow_enabled = false
	world_environment.environment = environment
	viewport.transparent_bg = true


func _wire_signals() -> void:
	grid_view.cell_pressed.connect(game_manager.request_place)
	ui.undo_requested.connect(game_manager.request_undo)
	ui.hold_requested.connect(game_manager.request_hold)
	ui.next_level_requested.connect(game_manager.request_next_level)
	ui.reset_progress_requested.connect(game_manager.request_reset_progress)
	ui.wind_requested.connect(game_manager.request_shift)
	ui.charge_booster_requested.connect(game_manager.request_charge_booster)
	ui.sound_toggle_requested.connect(_on_sound_toggle)

	game_manager.score_changed.connect(ui.set_score)
	game_manager.level_progress_changed.connect(ui.set_level_progress)
	game_manager.level_changed.connect(_on_level_changed)
	game_manager.level_transition_started.connect(ui.show_level_transition)
	game_manager.queue_changed.connect(ui.set_queue)
	game_manager.state_changed.connect(ui.set_state)
	game_manager.combo_announced.connect(ui.show_combo)
	game_manager.bonus_triggered.connect(ui.show_bonus)
	game_manager.soft_reset_started.connect(ui.show_soft_reset)
	game_manager.soft_reset_finished.connect(ui.hide_soft_reset)
	game_manager.undo_state_changed.connect(ui.set_undo_available)
	game_manager.hold_changed.connect(ui.set_hold)
	game_manager.boost_changed.connect(ui.set_boost)
	game_manager.wind_selection_changed.connect(ui.set_wind_selection)


func _on_sound_toggle() -> void:
	var audio: Node = get_node_or_null("/root/AudioManager")
	if audio == null:
		return
	audio.call("toggle_mute")
	ui.set_sound_muted(bool(audio.call("is_muted")))


func _on_level_changed(level: LevelConfig, animate_background: bool) -> void:
	_apply_level(level, animate_background)
	ui.set_level(level)
	var audio: Node = get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("set_era", "japan" if level.level <= 4 else "medieval")
	if weather != null:
		weather.set_level(level)


func _apply_level(level: LevelConfig, animate_background: bool) -> void:
	_current_level = level.level
	background.show_level(level, animate_background)
	camera.apply_level(level, level.grid_scale)
	grid_view.build_grid(level.grid_size)
	grid_view.apply_calibration(level.grid_scale)
	grid_view.apply_tile_theme(level.tile_top_color, level.tile_base_color)
	_cal_scale = level.grid_scale
	_cal_offset = level.grid_offset
	_cal_zoom = level.camera_size
	if _calibrating:
		_update_calibration_label()


func _build_calibration_overlay() -> void:
	_cal_layer = CanvasLayer.new()
	_cal_layer.name = "CalibrationOverlay"
	_cal_layer.layer = 100
	add_child(_cal_layer)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.02
	panel.anchor_top = 0.56
	panel.anchor_right = 0.58
	panel.anchor_bottom = 0.74
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.08, 0.07, 0.78)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	panel.add_theme_stylebox_override("panel", style)
	_cal_layer.add_child(panel)
	_cal_label = Label.new()
	_cal_label.add_theme_font_size_override("font_size", 13)
	_cal_label.add_theme_color_override("font_color", Color("#fff2cd"))
	_cal_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_cal_label)
	_cal_label.visible = false
	panel.visible = false
	_cal_label.set_meta("panel", panel)
	_calibrating = false


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.keycode == KEY_F2 or key.physical_keycode == KEY_F2:
		_calibrating = not _calibrating
		_cal_label.visible = _calibrating
		(_cal_label.get_meta("panel") as Control).visible = _calibrating
		_update_calibration_label()
		get_viewport().set_input_as_handled()
		return
	if not _calibrating:
		return
	var handled: bool = true
	match key.keycode:
		KEY_LEFT:
			_cal_offset.x -= 4.0
		KEY_RIGHT:
			_cal_offset.x += 4.0
		KEY_UP:
			_cal_offset.y -= 4.0
		KEY_DOWN:
			_cal_offset.y += 4.0
		KEY_Q:
			_cal_scale = maxf(0.2, _cal_scale - 0.01)
		KEY_E:
			_cal_scale = minf(2.0, _cal_scale + 0.01)
		KEY_PAGEUP:
			_cal_zoom = maxf(5.0, _cal_zoom - 0.1)
		KEY_PAGEDOWN:
			_cal_zoom = minf(20.0, _cal_zoom + 0.1)
		KEY_F4:
			print("LEVEL %d  offset=(%.0f, %.0f)  grid_scale=%.4f  camera_size=%.2f" % [
				_current_level, _cal_offset.x, _cal_offset.y, _cal_scale, _cal_zoom,
			])
		_:
			handled = false
	if handled:
		camera.set_calibration(_cal_offset, _cal_zoom, _cal_scale)
		grid_view.apply_calibration(_cal_scale)
		_update_calibration_label()
		get_viewport().set_input_as_handled()


func _update_calibration_label() -> void:
	if _cal_label == null:
		return
	_cal_label.text = "F2 калибровка  •  L%d\noffset (%.0f, %.0f)   scale %.3f   zoom %.2f\n←/→/↑/↓ offset   Q/E scale   PgUp/PgDn zoom   F4 print" % [
		_current_level, _cal_offset.x, _cal_offset.y, _cal_scale, _cal_zoom,
	]
