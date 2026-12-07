class_name UIController
extends CanvasLayer
## Cozy HUD: score, current/next pet previews, undo and soft-reset banner.
## Built in code so the visual tree stays in one readable file.

signal undo_requested
signal hold_requested
signal next_level_requested
signal reset_progress_requested
signal wind_requested(direction: Vector2i)
signal charge_booster_requested
signal sound_toggle_requested

const ANIMAL_SCENE: PackedScene = preload("res://scenes/animal.tscn")

const INK := Color("#29443c")
const INK_SOFT := Color("#527068")
const CREAM := Color("#fff6e3")
const CREAM_DARK := Color("#f4e4c6")
const CORAL := Color("#ec7a64")
const GOLD := Color("#f1b84b")
const GREEN := Color("#3d8c74")
const GREEN_DARK := Color("#2e6a58")
const RUSSIAN_NAMES: Array[String] = [
	"Пчела", "Цыплёнок", "Кролик", "Рыбка", "Пингвин",
	"Лиса", "Свинка", "Панда", "Тигр", "Лев",
]

var tier_table: AnimalTierTable

var _root: Control
var _vbox: VBoxContainer
var _hint_label: Label
var _score_panel: PanelContainer
var _score_label: Label
var _score_tween: Tween
var _level_label: Label
var _season_label: Label
var _progress_bar: ProgressBar
var _progress_text: Label
var _next_level_button: Button
var _reset_button: Button
var _reset_dialog: ConfirmationDialog
var _current_config: LevelConfig
var _level_score: int = 0
var _level_target: int = 0
var _total_score: int = 0
var _can_advance: bool = false
var _displayed_score: float = 0.0
var _score_flash_tween: Tween
var _score_delta_label: Label

var _current_viewport: SubViewport
var _next_viewport: SubViewport
var _hold_viewport: SubViewport
var _current_name: Label
var _current_tier_label: Label
var _next_name: Label
var _next_tier_label: Label
var _current_card: Control

var _undo_button: Button
var _undo_available: bool = false
var _state: int = 0
var _input_locked: bool = false

var _hold_button: Button
var _boost_bar: ProgressBar
var _boost_text: Label
var _wind_buttons: Array[Button] = []
var _charge_button: Button
var _boost_charge: int = 0
var _boost_can_shift: bool = false
var _boost_can_buy: bool = false
var _sound_button: Button
var _muted: bool = false
var _wind_selected: bool = false
var _hold_name: Label
var _hold_status: Label
var _hold_tier: int = 0
var _hold_can_use: bool = false

var _combo_label: Label
var _combo_tween: Tween

var _reset_overlay: Control
var _reset_title: Label
var _reset_subtitle: Label
var _reset_bonus: Label

var _fx_sprite: Sprite2D
var _fx_tween: Tween


func _ready() -> void:
	layer = 10
	_build_effect_sprite()
	_build_ui()


func setup(table: AnimalTierTable) -> void:
	tier_table = table


func set_score(score: int, delta: int) -> void:
	if _score_tween != null:
		_score_tween.kill()
	_score_tween = create_tween()
	_score_tween.tween_method(_apply_displayed_score, _displayed_score, float(score), 0.34) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if delta > 0:
		_flash_score(delta)


func set_queue(current_tier: int, next_tier: int) -> void:
	_render_preview(_current_viewport, current_tier)
	_render_preview(_next_viewport, next_tier)
	_current_name.text = _russian_name(current_tier)
	_next_name.text = _russian_name(next_tier)
	if current_tier > 0:
		_current_tier_label.text = "УРОВЕНЬ %d" % current_tier
	else:
		_current_tier_label.text = ""
	if next_tier > 0:
		_next_tier_label.text = "УРОВЕНЬ %d" % next_tier
	else:
		_next_tier_label.text = ""


func set_level(config: LevelConfig) -> void:
	if config == null:
		return
	_current_config = config
	if _level_label != null:
		_level_label.text = "УРОВЕНЬ %d • %s" % [config.level, config.location]
		_season_label.text = "%s · %d×%d" % [config.season, config.grid_size, config.grid_size]
	if _next_level_button != null:
		_next_level_button.visible = false


func set_level_progress(level: int, level_score: int, target: int, total: int,
		can_advance: bool) -> void:
	_level_score = level_score
	_level_target = target
	_total_score = total
	_can_advance = can_advance
	if _progress_bar == null:
		return
	if target <= 0:
		_progress_bar.max_value = 1.0
		_progress_bar.value = 1.0
		_progress_text.text = "∞"
	else:
		_progress_bar.max_value = float(target)
		_progress_bar.value = clampf(float(level_score), 0.0, float(target))
		_progress_text.text = "%s / %s" % [_format_number(level_score), _format_number(target)]
	if _next_level_button != null:
		_next_level_button.visible = can_advance and level < 8
	if _level_label != null and _current_config != null:
		_level_label.text = "УРОВЕНЬ %d • %s" % [level, _current_config.location]


func set_state(new_state: int) -> void:
	_state = new_state
	if _next_level_button != null and new_state != 0:
		_next_level_button.visible = false
	if _input_locked:
		_update_undo_button()
		_update_hold_button()
		return
	match new_state:
		0:
			_hint_label.text = "Ветер: выбери направление" if _wind_selected else "Выбери пустую клетку"
			_current_card.modulate = Color.WHITE
		1:
			_hint_label.text = "Соединяем зверьков…"
			_current_card.modulate = Color(1, 1, 1, 0.55)
		2:
			_hint_label.text = "Остров отдыхает…"
			_current_card.modulate = Color(1, 1, 1, 0.55)
	_update_undo_button()
	_update_hold_button()
	_update_boost_ui()


func set_undo_available(available: bool) -> void:
	_undo_available = available
	_update_undo_button()


func set_hold(held_tier: int, can_use: bool) -> void:
	_hold_tier = held_tier
	_hold_can_use = can_use
	_render_preview(_hold_viewport, held_tier)
	_hold_name.text = _russian_name(held_tier) if held_tier > 0 else "ПУСТО"
	_update_hold_button()


func set_wind_selection(has_selection: bool) -> void:
	_wind_selected = has_selection
	if _state == 0 and _hint_label != null:
		_hint_label.text = "Ветер: выбери направление" if has_selection else "Выбери пустую клетку"


func set_boost(charge: int, can_shift: bool, can_buy: bool) -> void:
	_boost_charge = charge
	_boost_can_shift = can_shift
	_boost_can_buy = can_buy
	_update_boost_ui()


func set_sound_muted(muted: bool) -> void:
	_muted = muted
	if _sound_button != null:
		_sound_button.text = "×" if muted else "♪"
		_sound_button.tooltip_text = "Включить звук" if muted else "Выключить звук"
		_sound_button.add_theme_color_override("font_color", CORAL if muted else INK)


func show_combo(cascade_index: int, multiplier: float, points: int, _group_size: int) -> void:
	if cascade_index <= 0:
		return
	if _combo_tween != null:
		_combo_tween.kill()
	_combo_label.text = "КОМБО ×%s\n+%s" % [_format_multiplier(multiplier), _format_number(points)]
	_combo_label.modulate = Color(1, 1, 1, 0)
	_combo_label.visible = true
	_combo_label.pivot_offset = _combo_label.size * 0.5
	_combo_label.scale = Vector2(0.72, 0.72)
	_combo_tween = create_tween()
	_combo_tween.set_parallel(true)
	_combo_tween.tween_property(_combo_label, "modulate:a", 1.0, 0.10)
	_combo_tween.tween_property(_combo_label, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_combo_tween.set_parallel(false)
	_combo_tween.tween_interval(0.52)
	_combo_tween.tween_property(_combo_label, "modulate:a", 0.0, 0.25)
	_combo_tween.tween_callback(func() -> void: _combo_label.visible = false)
	_play_effect("02-plasma" if cascade_index >= 2 else "05-fire")


func show_bonus(points: int) -> void:
	if _combo_tween != null:
		_combo_tween.kill()
	_combo_label.text = "БОНУС ×2\n+%s" % _format_number(points)
	_combo_label.modulate = Color(1, 1, 1, 0)
	_combo_label.visible = true
	_combo_label.pivot_offset = _combo_label.size * 0.5
	_combo_label.scale = Vector2(0.72, 0.72)
	_combo_tween = create_tween()
	_combo_tween.set_parallel(true)
	_combo_tween.tween_property(_combo_label, "modulate:a", 1.0, 0.10)
	_combo_tween.tween_property(_combo_label, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_combo_tween.set_parallel(false)
	_combo_tween.tween_interval(0.60)
	_combo_tween.tween_property(_combo_label, "modulate:a", 0.0, 0.25)
	_combo_tween.tween_callback(func() -> void: _combo_label.visible = false)
	_play_effect("01-soap")


func show_soft_reset(animal_count: int, bonus: int) -> void:
	_play_effect("04-light")
	_reset_title.text = "ПОЛЕ ЗАПОЛНЕНО!"
	_reset_subtitle.text = "%d зверьков улетают в небо" % animal_count
	_reset_bonus.text = "+%s уюта" % _format_number(bonus)
	_reset_overlay.visible = true
	_reset_overlay.modulate = Color(1, 1, 1, 0)
	var tween: Tween = create_tween()
	tween.tween_property(_reset_overlay, "modulate:a", 1.0, 0.18)


func show_level_transition(next_level: int, bonus: int, animal_count: int) -> void:
	_play_effect(_season_effect())
	_reset_title.text = "УРОВЕНЬ %d" % next_level
	_reset_subtitle.text = "%d зверьков улетают · новый пейзаж" % animal_count
	_reset_bonus.text = "+%s уюта" % _format_number(bonus)
	_reset_overlay.visible = true
	_reset_overlay.modulate = Color(1, 1, 1, 0)
	var tween: Tween = create_tween()
	tween.tween_property(_reset_overlay, "modulate:a", 1.0, 0.18)


func hide_soft_reset() -> void:
	if not _reset_overlay.visible:
		return
	var tween: Tween = create_tween()
	tween.tween_property(_reset_overlay, "modulate:a", 0.0, 0.25)
	tween.tween_callback(func() -> void:
		_reset_overlay.visible = false
		_reset_overlay.modulate = Color.WHITE
	)


func _build_effect_sprite() -> void:
	_fx_sprite = Sprite2D.new()
	_fx_sprite.name = "EffectBurst"
	_fx_sprite.centered = true
	_fx_sprite.visible = false
	_fx_sprite.z_index = -1
	_fx_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fx_sprite.position = Vector2(360, 545)
	add_child(_fx_sprite)


func _play_effect(effect_id: String) -> void:
	var path: String = "res://assets/effects/%s.png" % effect_id
	if not ResourceLoader.exists(path):
		return
	var texture: Texture2D = load(path) as Texture2D
	if texture == null:
		return
	if _fx_tween != null:
		_fx_tween.kill()
	_fx_sprite.texture = texture
	_fx_sprite.hframes = 12
	_fx_sprite.vframes = 1
	_fx_sprite.frame = 0
	_fx_sprite.scale = Vector2(2.2, 2.2)
	_fx_sprite.modulate = Color(1, 1, 1, 0.95)
	_fx_sprite.visible = true
	_fx_tween = create_tween()
	_fx_tween.tween_method(_set_effect_frame, 0.0, 11.0, 0.42)
	_fx_tween.parallel().tween_property(_fx_sprite, "scale", Vector2(5.0, 5.0), 0.42) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fx_tween.tween_property(_fx_sprite, "modulate:a", 0.0, 0.22)
	_fx_tween.tween_callback(func() -> void: _fx_sprite.visible = false)


func _set_effect_frame(value: float) -> void:
	_fx_sprite.frame = clampi(roundi(value), 0, 11)


func _season_effect() -> String:
	if _current_config == null:
		return "04-light"
	match _current_config.season:
		"ЗИМА":
			return "08-ice"
		"ОСЕНЬ":
			return "05-fire"
		"САКУРА":
			return "01-soap"
		_:
			return "04-light"


# --------------------------------------------------------------------------
# Construction
# --------------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 26)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(margin)

	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 10)
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(_vbox)

	_vbox.add_child(_build_header())

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(spacer)

	var hint_panel := PanelContainer.new()
	hint_panel.add_theme_stylebox_override("panel", _hint_style())
	hint_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(hint_panel)
	_hint_label = _make_label("Выбери пустую клетку", 21, INK, true)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_constant_override("outline_size", 0)
	hint_panel.add_child(_hint_label)

	_build_wind_panel()
	_build_dock()
	_build_undo()

	_combo_label = _make_label("", 46, CREAM, true)
	_combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_combo_label.add_theme_color_override("font_outline_color", INK)
	_combo_label.add_theme_constant_override("outline_size", 12)
	_combo_label.anchor_left = 0.08
	_combo_label.anchor_right = 0.92
	_combo_label.anchor_top = 0.35
	_combo_label.anchor_bottom = 0.46
	_combo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_label.visible = false
	_root.add_child(_combo_label)

	_build_reset_overlay()


func _build_header() -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", -1)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left_panel := PanelContainer.new()
	left_panel.add_theme_stylebox_override("panel", _panel_style(Color(1, 0.965, 0.89, 0.84), 20, true))
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_panel.add_child(title_box)
	header.add_child(left_panel)

	var title := _make_label("CUBEZOO", 38, GREEN_DARK, true)
	title.add_theme_color_override("font_outline_color", Color(1, 0.96, 0.88, 0.9))
	title.add_theme_constant_override("outline_size", 5)
	title.add_theme_color_override("font_shadow_color", Color(0.08, 0.19, 0.16, 0.45))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title_box.add_child(title)

	_level_label = _make_label("УРОВЕНЬ 1 • ЯПОНИЯ", 18, INK, true)
	_level_label.add_theme_color_override("font_outline_color", Color(1, 0.96, 0.88, 0.8))
	_level_label.add_theme_constant_override("outline_size", 3)
	title_box.add_child(_level_label)

	_season_label = _make_label("ЛЕТО · 5×5", 14, INK_SOFT, true)
	_season_label.add_theme_color_override("font_outline_color", Color(1, 0.96, 0.88, 0.7))
	_season_label.add_theme_constant_override("outline_size", 2)
	title_box.add_child(_season_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(280, 18)
	_progress_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_progress_bar.show_percentage = false
	_progress_bar.max_value = 1.0
	_progress_bar.value = 0.0
	_progress_bar.add_theme_stylebox_override("background", _progress_style(Color(0.16, 0.23, 0.20, 0.55)))
	_progress_bar.add_theme_stylebox_override("fill", _progress_style(GOLD))
	title_box.add_child(_progress_bar)

	_progress_text = _make_label("0 / 2 500", 14, INK, true)
	_progress_text.add_theme_color_override("font_outline_color", Color(1, 0.96, 0.88, 0.9))
	_progress_text.add_theme_constant_override("outline_size", 3)
	title_box.add_child(_progress_text)

	_next_level_button = Button.new()
	_next_level_button.text = "СЛЕДУЮЩИЙ УРОВЕНЬ  →"
	_next_level_button.custom_minimum_size = Vector2(240, 42)
	_next_level_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_next_level_button.focus_mode = Control.FOCUS_NONE
	_next_level_button.visible = false
	_next_level_button.add_theme_font_size_override("font_size", 16)
	_next_level_button.add_theme_color_override("font_color", CREAM)
	_next_level_button.add_theme_color_override("font_hover_color", CREAM)
	_next_level_button.add_theme_stylebox_override("normal", _button_style(GREEN, GREEN_DARK))
	_next_level_button.add_theme_stylebox_override("hover", _button_style(GREEN.lightened(0.08), GREEN_DARK))
	_next_level_button.add_theme_stylebox_override("pressed", _button_style(GREEN_DARK, GREEN_DARK))
	_next_level_button.pressed.connect(func() -> void: next_level_requested.emit())
	title_box.add_child(_next_level_button)

	var right_column := VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 6)
	right_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(right_column)

	_score_panel = PanelContainer.new()
	_score_panel.add_theme_stylebox_override("panel", _panel_style(CREAM, 20, true))
	_score_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_column.add_child(_score_panel)

	var score_box := VBoxContainer.new()
	score_box.add_theme_constant_override("separation", -3)
	score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_panel.add_child(score_box)

	var score_caption := _make_label("♥  УЮТ", 15, CORAL, true)
	score_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_box.add_child(score_caption)

	_score_label = _make_label("0", 36, INK, true)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_box.add_child(_score_label)

	_score_delta_label = _make_label("", 18, GREEN_DARK, true)
	_score_delta_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_delta_label.modulate = Color(1, 1, 1, 0)
	score_box.add_child(_score_delta_label)

	var utility_row := HBoxContainer.new()
	utility_row.add_theme_constant_override("separation", 4)
	utility_row.alignment = BoxContainer.ALIGNMENT_CENTER
	right_column.add_child(utility_row)

	_reset_button = Button.new()
	_reset_button.text = "↺"
	_reset_button.tooltip_text = "Сбросить прогресс"
	_reset_button.custom_minimum_size = Vector2(50, 32)
	_reset_button.focus_mode = Control.FOCUS_NONE
	_reset_button.add_theme_font_size_override("font_size", 18)
	_reset_button.add_theme_color_override("font_color", INK_SOFT)
	_reset_button.add_theme_color_override("font_hover_color", INK)
	_reset_button.add_theme_stylebox_override("normal", _compact_button_style(Color(1, 0.97, 0.9, 0.72), Color(0.16, 0.38, 0.31, 0.18)))
	_reset_button.add_theme_stylebox_override("hover", _compact_button_style(CREAM, GREEN))
	_reset_button.add_theme_stylebox_override("pressed", _compact_button_style(GOLD, GREEN_DARK))
	_reset_button.pressed.connect(_open_reset_confirmation)
	utility_row.add_child(_reset_button)

	_sound_button = Button.new()
	_sound_button.text = "♪"
	_sound_button.tooltip_text = "Выключить звук"
	_sound_button.custom_minimum_size = Vector2(50, 32)
	_sound_button.focus_mode = Control.FOCUS_NONE
	_sound_button.add_theme_font_size_override("font_size", 20)
	_sound_button.add_theme_color_override("font_color", INK)
	_sound_button.add_theme_color_override("font_hover_color", INK)
	_sound_button.add_theme_stylebox_override("normal", _compact_button_style(Color(1, 0.97, 0.9, 0.72), Color(0.16, 0.38, 0.31, 0.18)))
	_sound_button.add_theme_stylebox_override("hover", _compact_button_style(CREAM, GREEN))
	_sound_button.add_theme_stylebox_override("pressed", _compact_button_style(GOLD, GREEN_DARK))
	_sound_button.pressed.connect(func() -> void: sound_toggle_requested.emit())
	utility_row.add_child(_sound_button)

	_reset_dialog = ConfirmationDialog.new()
	_reset_dialog.title = "Сбросить прогресс?"
	_reset_dialog.dialog_text = "Начать игру заново с уровня 1?\nВесь текущий прогресс будет удалён."
	_reset_dialog.ok_button_text = "Сбросить"
	_reset_dialog.confirmed.connect(func() -> void: reset_progress_requested.emit())
	add_child(_reset_dialog)

	return header


func _open_reset_confirmation() -> void:
	if _reset_dialog != null:
		_reset_dialog.popup_centered(Vector2i(340, 180))


func _progress_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 7
	style.corner_radius_top_right = 7
	style.corner_radius_bottom_left = 7
	style.corner_radius_bottom_right = 7
	return style


func _build_wind_panel() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _wind_style())
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_vbox.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(row)

	var title := _make_label("ВЕТЕР", 16, INK, true)
	row.add_child(title)

	_boost_bar = ProgressBar.new()
	_boost_bar.custom_minimum_size = Vector2(112, 16)
	_boost_bar.show_percentage = false
	_boost_bar.max_value = 100.0
	_boost_bar.value = 0.0
	_boost_bar.add_theme_stylebox_override("background", _progress_style(Color(0.16, 0.23, 0.20, 0.42)))
	_boost_bar.add_theme_stylebox_override("fill", _progress_style(Color("#62d5c0")))
	row.add_child(_boost_bar)

	_boost_text = _make_label("0%", 14, INK_SOFT, true)
	_boost_text.custom_minimum_size = Vector2(42, 0)
	row.add_child(_boost_text)

	var directions: Array = [
		{"label": "↖", "dir": Vector2i.LEFT},
		{"label": "↗", "dir": Vector2i.UP},
		{"label": "↙", "dir": Vector2i.DOWN},
		{"label": "↘", "dir": Vector2i.RIGHT},
	]
	for def: Dictionary in directions:
		var button := Button.new()
		button.text = String(def["label"])
		button.custom_minimum_size = Vector2(38, 34)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 19)
		button.add_theme_color_override("font_color", CREAM)
		button.add_theme_color_override("font_hover_color", CREAM)
		button.add_theme_color_override("font_disabled_color", Color(0.35, 0.42, 0.38, 0.5))
		button.add_theme_stylebox_override("normal", _compact_button_style(GREEN, GREEN_DARK))
		button.add_theme_stylebox_override("hover", _compact_button_style(GREEN.lightened(0.08), GREEN_DARK))
		button.add_theme_stylebox_override("pressed", _compact_button_style(GREEN_DARK, GREEN_DARK))
		button.add_theme_stylebox_override("disabled", _compact_button_style(Color(0.86, 0.84, 0.76, 0.55), Color(0.16, 0.38, 0.31, 0.1)))
		var direction: Vector2i = def["dir"] as Vector2i
		button.pressed.connect(func() -> void: wind_requested.emit(direction))
		row.add_child(button)
		_wind_buttons.append(button)

	_charge_button = Button.new()
	_charge_button.text = "ЗАРЯД 500"
	_charge_button.custom_minimum_size = Vector2(104, 34)
	_charge_button.focus_mode = Control.FOCUS_NONE
	_charge_button.add_theme_font_size_override("font_size", 12)
	_charge_button.add_theme_color_override("font_color", CREAM)
	_charge_button.add_theme_color_override("font_disabled_color", Color(0.35, 0.42, 0.38, 0.48))
	_charge_button.add_theme_stylebox_override("normal", _compact_button_style(CORAL.darkened(0.08), CORAL.darkened(0.3)))
	_charge_button.add_theme_stylebox_override("hover", _compact_button_style(CORAL, CORAL.darkened(0.25)))
	_charge_button.add_theme_stylebox_override("pressed", _compact_button_style(CORAL.darkened(0.2), CORAL.darkened(0.35)))
	_charge_button.add_theme_stylebox_override("disabled", _compact_button_style(Color(0.86, 0.84, 0.76, 0.55), Color(0.16, 0.38, 0.31, 0.1)))
	_charge_button.pressed.connect(func() -> void: charge_booster_requested.emit())
	row.add_child(_charge_button)


func _build_dock() -> void:
	var dock := PanelContainer.new()
	dock.add_theme_stylebox_override("panel", _panel_style(CREAM, 24, true))
	_vbox.add_child(dock)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	dock.add_child(row)

	var current_box := HBoxContainer.new()
	current_box.add_theme_constant_override("separation", 10)
	current_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	current_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(current_box)
	_current_card = current_box

	var current_preview := _create_preview(94)
	current_box.add_child(current_preview)
	_current_viewport = _find_viewport(current_preview)

	var current_text := VBoxContainer.new()
	current_text.add_theme_constant_override("separation", -2)
	current_text.alignment = BoxContainer.ALIGNMENT_CENTER
	current_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	current_box.add_child(current_text)

	var now_caption := _make_label("СЕЙЧАС", 13, INK_SOFT, false)
	current_text.add_child(now_caption)
	_current_name = _make_label("—", 26, INK, true)
	current_text.add_child(_current_name)
	_current_tier_label = _make_label("", 14, GREEN, false)
	current_text.add_child(_current_tier_label)

	var arrow := _make_label("→", 28, Color("#c6ad87"), true)
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(arrow)

	var next_box := HBoxContainer.new()
	next_box.add_theme_constant_override("separation", 8)
	next_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(next_box)

	var next_preview := _create_preview(74)
	next_box.add_child(next_preview)
	_next_viewport = _find_viewport(next_preview)

	var next_text := VBoxContainer.new()
	next_text.add_theme_constant_override("separation", -2)
	next_text.alignment = BoxContainer.ALIGNMENT_CENTER
	next_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	next_box.add_child(next_text)

	var next_caption := _make_label("ДАЛЕЕ", 13, INK_SOFT, false)
	next_text.add_child(next_caption)
	_next_name = _make_label("—", 22, INK, true)
	next_text.add_child(_next_name)
	_next_tier_label = _make_label("", 13, GREEN, false)
	next_text.add_child(_next_tier_label)

	var divider := ColorRect.new()
	divider.color = Color(0.16, 0.38, 0.31, 0.14)
	divider.custom_minimum_size = Vector2(1, 72)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(divider)

	_hold_button = Button.new()
	_hold_button.text = ""
	_hold_button.custom_minimum_size = Vector2(158, 104)
	_hold_button.focus_mode = Control.FOCUS_NONE
	_hold_button.add_theme_stylebox_override("normal", _hold_style(CREAM_DARK, Color(0.16, 0.38, 0.31, 0.18)))
	_hold_button.add_theme_stylebox_override("hover", _hold_style(Color("#fff1d4"), GOLD))
	_hold_button.add_theme_stylebox_override("pressed", _hold_style(Color("#f0dfbd"), GOLD))
	_hold_button.add_theme_stylebox_override("disabled", _hold_style(Color(0.95, 0.90, 0.80, 0.72), Color(0.16, 0.38, 0.31, 0.10)))
	_hold_button.pressed.connect(func() -> void: hold_requested.emit())
	row.add_child(_hold_button)

	var hold_margin := MarginContainer.new()
	hold_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hold_margin.add_theme_constant_override("margin_left", 7)
	hold_margin.add_theme_constant_override("margin_right", 7)
	hold_margin.add_theme_constant_override("margin_top", 6)
	hold_margin.add_theme_constant_override("margin_bottom", 6)
	hold_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hold_button.add_child(hold_margin)

	var hold_row := HBoxContainer.new()
	hold_row.add_theme_constant_override("separation", 5)
	hold_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hold_margin.add_child(hold_row)

	var hold_preview := _create_preview(54)
	hold_row.add_child(hold_preview)
	_hold_viewport = _find_viewport(hold_preview)

	var hold_text := VBoxContainer.new()
	hold_text.add_theme_constant_override("separation", -3)
	hold_text.alignment = BoxContainer.ALIGNMENT_CENTER
	hold_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hold_row.add_child(hold_text)

	var hold_caption := _make_label("ЗАПАС", 12, INK_SOFT, false)
	hold_text.add_child(hold_caption)
	_hold_name = _make_label("ПУСТО", 18, INK, true)
	hold_text.add_child(_hold_name)
	_hold_status = _make_label("отложить", 12, GREEN, false)
	hold_text.add_child(_hold_status)


func _build_undo() -> void:
	_undo_button = Button.new()
	_undo_button.text = "↩   ОТМЕНИТЬ ХОД"
	_undo_button.custom_minimum_size = Vector2(0, 64)
	_undo_button.focus_mode = Control.FOCUS_NONE
	_undo_button.add_theme_font_size_override("font_size", 22)
	_undo_button.add_theme_color_override("font_color", CREAM)
	_undo_button.add_theme_color_override("font_hover_color", CREAM)
	_undo_button.add_theme_color_override("font_pressed_color", CREAM)
	_undo_button.add_theme_color_override("font_disabled_color", Color(0.35, 0.42, 0.38, 0.48))
	_undo_button.add_theme_stylebox_override("normal", _button_style(GREEN, GREEN_DARK))
	_undo_button.add_theme_stylebox_override("hover", _button_style(GREEN.lightened(0.08), GREEN_DARK))
	_undo_button.add_theme_stylebox_override("pressed", _button_style(GREEN_DARK, GREEN_DARK))
	_undo_button.add_theme_stylebox_override("disabled", _button_style(CREAM_DARK, Color("#d9c9ab")))
	_undo_button.disabled = true
	_undo_button.pressed.connect(func() -> void: undo_requested.emit())
	_vbox.add_child(_undo_button)


func _build_reset_overlay() -> void:
	var overlay := ColorRect.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.05, 0.13, 0.11, 0.22)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_root.add_child(overlay)
	_reset_overlay = overlay

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.anchor_top = 0.22
	center.anchor_bottom = 0.55
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(CREAM, 26, true))
	panel.custom_minimum_size = Vector2(330, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	_reset_title = _make_label("ПОЛЕ ЗАПОЛНЕНО!", 27, INK, true)
	_reset_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_reset_title)

	_reset_subtitle = _make_label("", 15, INK_SOFT, false)
	_reset_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_reset_subtitle)

	_reset_bonus = _make_label("", 35, CORAL, true)
	_reset_bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_reset_bonus)


# --------------------------------------------------------------------------
# Previews and helpers
# --------------------------------------------------------------------------

func _create_preview(size: int) -> SubViewportContainer:
	var holder := SubViewportContainer.new()
	holder.custom_minimum_size = Vector2(size, size)
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var viewport := SubViewport.new()
	viewport.size = Vector2i(192, 192)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_4X
	holder.add_child(viewport)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.82
	camera.position = Vector3(1.35, 1.05, 1.75)
	viewport.add_child(camera)
	camera.look_at_from_position(camera.position, Vector3(0, 0.31, 0), Vector3.UP)
	camera.current = true

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-46, -42, 0)
	key.light_energy = 1.35
	viewport.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-5, 145, 0)
	fill.light_energy = 0.55
	viewport.add_child(fill)

	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#fff1d8")
	environment.ambient_light_energy = 0.75
	world.environment = environment
	viewport.add_child(world)
	return holder


func _find_viewport(holder: SubViewportContainer) -> SubViewport:
	for child: Node in holder.get_children():
		if child is SubViewport:
			return child as SubViewport
	return null


func _render_preview(viewport: SubViewport, tier: int) -> void:
	if viewport == null:
		return
	for child: Node in viewport.get_children():
		if child is AnimalUnit:
			child.queue_free()
	if tier <= 0 or tier_table == null:
		return
	var unit: AnimalUnit = ANIMAL_SCENE.instantiate() as AnimalUnit
	viewport.add_child(unit)
	unit.position = Vector3.ZERO
	var entry: AnimalTier = tier_table.get_tier(tier)
	unit.setup(tier, entry.model_path if entry != null else "", entry.fallback_color if entry != null else Color.WHITE)
	unit.start_idle()


func _update_undo_button() -> void:
	if _undo_button == null:
		return
	_undo_button.disabled = not (_undo_available and _state == 0 and not _input_locked)


func _update_hold_button() -> void:
	if _hold_button == null:
		return
	var usable: bool = _hold_can_use and _state == 0 and not _input_locked
	_hold_button.disabled = not usable
	if _input_locked:
		_hold_status.text = "осмотр"
	elif _state != 0:
		_hold_status.text = "ждём ход"
	elif _hold_tier > 0 and usable:
		_hold_status.text = "обменять"
	elif _hold_tier > 0:
		_hold_status.text = "до хода"
	elif usable:
		_hold_status.text = "отложить"
	else:
		_hold_status.text = "до хода"


func _update_boost_ui() -> void:
	if _boost_bar == null:
		return
	_boost_bar.value = float(_boost_charge)
	_boost_text.text = "%d%%" % _boost_charge
	var active: bool = _boost_can_shift and _state == 0 and not _input_locked
	for button: Button in _wind_buttons:
		button.disabled = not active
	if _charge_button != null:
		_charge_button.visible = _boost_charge < 100
		_charge_button.disabled = not (_boost_can_buy and _state == 0 and not _input_locked)


func _apply_displayed_score(value: float) -> void:
	_displayed_score = value
	_score_label.text = _format_number(roundi(value))


func _flash_score(delta: int) -> void:
	if _score_flash_tween != null:
		_score_flash_tween.kill()
	_score_label.pivot_offset = _score_label.size * 0.5
	_score_flash_tween = create_tween()
	_score_flash_tween.tween_property(_score_label, "scale", Vector2(1.13, 1.13), 0.10) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_score_flash_tween.tween_property(_score_label, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_score_delta_label.text = "+%s" % _format_number(delta)
	_score_delta_label.modulate = Color(1, 1, 1, 1)
	var delta_tween: Tween = create_tween()
	delta_tween.tween_interval(0.34)
	delta_tween.tween_property(_score_delta_label, "modulate:a", 0.0, 0.32)


func _russian_name(tier: int) -> String:
	if tier >= 1 and tier <= RUSSIAN_NAMES.size():
		return RUSSIAN_NAMES[tier - 1]
	return "—"


func _format_number(value: int) -> String:
	var digits: String = str(absi(value))
	var out: String = ""
	var count: int = 0
	for index: int in range(digits.length() - 1, -1, -1):
		out = digits[index] + out
		count += 1
		if count % 3 == 0 and index > 0:
			out = " " + out
	return ("-" + out) if value < 0 else out


func _format_multiplier(value: float) -> String:
	return "%.1f" % value


func _make_label(text: String, font_size: int, color: Color, bold: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.32))
	label.add_theme_constant_override("outline_size", 2 if bold else 0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel_style(color: Color, radius: int, shadow: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	if shadow:
		style.shadow_color = Color(0.08, 0.20, 0.16, 0.22)
		style.shadow_size = 8
		style.shadow_offset = Vector2(0, 5)
	return style


func _button_style(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(2)
	style.corner_radius_top_left = 18
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_left = 18
	style.corner_radius_bottom_right = 18
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	style.shadow_color = Color(0.08, 0.20, 0.16, 0.18)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0, 3)
	return style


func _compact_button_style(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _hold_style(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_left = 14
	style.corner_radius_bottom_right = 14
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _hint_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 0.965, 0.89, 0.84)
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	style.shadow_color = Color(0.08, 0.20, 0.16, 0.16)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	return style


func _wind_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 0.965, 0.89, 0.82)
	style.corner_radius_top_left = 14
	style.corner_radius_top_right = 14
	style.corner_radius_bottom_left = 14
	style.corner_radius_bottom_right = 14
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	style.shadow_color = Color(0.08, 0.20, 0.16, 0.15)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	return style
