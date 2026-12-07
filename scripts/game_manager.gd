class_name GameManager
extends Node
## Turn state machine, level progression, queue, hold, undo, soft reset and
## complete autosave. GridLogic remains the source of truth for the board.

signal state_changed(new_state: int)
signal score_changed(total_score: int, delta: int)
signal level_progress_changed(level: int, level_score: int, target: int,
	total_score: int, can_advance: bool)
signal level_changed(level: LevelConfig, animate_background: bool)
signal level_transition_started(next_level: int, bonus: int, animal_count: int)
signal queue_changed(current_tier: int, next_tier: int)
signal combo_announced(cascade_index: int, multiplier: float, points: int, group_size: int)
signal soft_reset_started(animal_count: int, bonus: int)
signal soft_reset_finished
signal undo_state_changed(available: bool)
signal hold_changed(held_tier: int, can_use: bool)
signal boost_changed(charge: int, can_shift: bool, can_buy: bool)
signal wind_selection_changed(has_selection: bool)
signal bonus_triggered(points: int)

enum State {
	WAITING_INPUT,
	RESOLVING,
	RESETTING,
}

var state: int = State.RESETTING
var logic: GridLogic
var grid_view: GridView
var tier_table: AnimalTierTable
var levels: LevelsConfig
var rng := RandomNumberGenerator.new()

var current_level: int = 1
var current_level_config: LevelConfig
var total_score: int = 0
var current_tier: int = 0
var next_tier: int = 0
var undo_available: bool = false
var hold_tier: int = 0
var hold_used: bool = false
var input_locked: bool = false
var selected_cell: Vector2i = Vector2i(-1, -1)

var previous_grid_state: Dictionary = {}
var previous_grid_size: int = 5
var previous_score: int = 0
var previous_total_score: int = 0
var previous_current_tier: int = 0
var previous_next_tier: int = 0
var previous_hold_tier: int = 0
var previous_hold_used: bool = false
var previous_cell_modifiers: Dictionary = {}
var previous_boost_charge: int = 0
var previous_turn_count: int = 0

var _hovered_cell: Vector2i = Vector2i(-1, -1)
var _has_hover: bool = false
var _pop_player: AudioStreamPlayer
var _merge_player: AudioStreamPlayer
var _reset_player: AudioStreamPlayer


func _ready() -> void:
	_create_audio_players()


func configure(view: GridView, levels_config: LevelsConfig) -> void:
	grid_view = view
	levels = levels_config
	tier_table = load("res://data/animal_tiers.tres") as AnimalTierTable
	if tier_table == null or levels == null or levels.count() != 8:
		push_error("CubeZoo: missing tier table or levels config")
		return
	rng.randomize()
	if not grid_view.cell_hovered.is_connected(preview_hover):
		grid_view.cell_hovered.connect(preview_hover)
	if not grid_view.cell_hover_ended.is_connected(clear_preview):
		grid_view.cell_hover_ended.connect(clear_preview)
	if not _load_saved_game():
		_start_new_game()


func _start_new_game() -> void:
	current_level = 1
	total_score = 0
	logic = GridLogic.new(tier_table, levels.get_level(1).grid_size)
	logic.boost_charge = 0
	logic.turn_count = 0
	current_level_config = levels.get_level(1)
	hold_tier = 0
	hold_used = false
	undo_available = false
	input_locked = false
	_clear_undo()
	current_tier = _roll_tier()
	next_tier = _roll_tier()
	grid_view.clear_board()
	grid_view.clear_modifiers()
	_apply_level(current_level_config, false)
	_emit_all(0)
	_set_state(State.WAITING_INPUT)
	_emit_boost()
	_emit_progress()
	_save_game()


func request_place(cell: Vector2i) -> void:
	if state != State.WAITING_INPUT or input_locked:
		return
	if logic == null:
		return
	if logic.is_occupied(cell):
		_select_wind_animal(cell)
		return
	if not logic.is_empty(cell) or current_tier < 1:
		return
	clear_preview()
	_clear_wind_selection()
	_place_and_resolve(cell)


func request_hold() -> void:
	if state != State.WAITING_INPUT or input_locked or hold_used:
		return
	if logic == null or current_tier < 1:
		return
	clear_preview()
	_clear_wind_selection()
	var result: Dictionary = logic.swap_hold(current_tier, hold_tier)
	if not bool(result["valid"]):
		return
	hold_tier = int(result["hold_tier"])
	if bool(result["needs_next"]):
		current_tier = next_tier
		next_tier = _roll_tier()
	else:
		current_tier = int(result["current_tier"])
	hold_used = true
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, false)
	_save_game()


func request_undo() -> void:
	if state != State.WAITING_INPUT or not undo_available or input_locked:
		return
	clear_preview()
	_clear_wind_selection()
	_undo_last_turn()


func request_next_level() -> void:
	if state != State.WAITING_INPUT or input_locked:
		return
	if not can_advance_level():
		return
	_advance_level()


func request_shift(direction: Vector2i) -> void:
	if state != State.WAITING_INPUT or input_locked or logic == null:
		return
	if logic.boost_charge < GridLogic.SHIFT_COST:
		return
	if selected_cell.x < 0 or logic.is_empty(selected_cell):
		return
	clear_preview()
	var source: Vector2i = selected_cell
	var before_grid: Dictionary = logic.grid.duplicate(true)
	var before_modifiers: Dictionary = logic.cell_modifiers.duplicate(true)
	var before_boost: int = logic.boost_charge
	var before_turn: int = logic.turn_count
	var before_score: int = logic.score
	var result: Dictionary = logic.shift_animal(source, direction)
	if int(result.get("moved_count", 0)) == 0:
		_emit_boost()
		return

	previous_grid_state = before_grid
	previous_grid_size = logic.size
	previous_cell_modifiers = before_modifiers
	previous_boost_charge = before_boost
	previous_turn_count = before_turn
	previous_score = before_score
	previous_total_score = total_score
	previous_current_tier = current_tier
	previous_next_tier = next_tier
	previous_hold_tier = hold_tier
	previous_hold_used = hold_used
	undo_available = true
	_clear_wind_selection()

	_set_state(State.RESOLVING)
	undo_state_changed.emit(false)
	hold_changed.emit(hold_tier, false)
	_audio_call("play_wind")
	_audio_call("vibrate_shift")
	await grid_view.animate_shift(result["moved"] as Array)
	await _play_merge_events(result["events"] as Array)
	grid_view.refresh_modifiers(logic.cell_modifiers)
	_set_state(State.WAITING_INPUT)
	undo_state_changed.emit(true)
	_emit_boost()
	_emit_progress()
	_save_game()


func request_charge_booster() -> void:
	if state != State.WAITING_INPUT or input_locked or logic == null:
		return
	if logic.boost_charge >= 100 or total_score < 500:
		return
	total_score -= 500
	logic.boost_charge = 100
	score_changed.emit(total_score, -500)
	_play_merge(0)
	_emit_boost()
	_save_game()


func request_reset_progress() -> void:
	if state != State.WAITING_INPUT:
		return
	input_locked = true
	clear_preview()
	_clear_wind_selection()
	_set_state(State.RESOLVING)
	grid_view.clear_board()
	var save_manager: Node = _save_manager()
	if save_manager != null:
		save_manager.call("clear_save")
	_start_new_game()


func set_input_locked(locked: bool) -> void:
	input_locked = locked
	if locked:
		clear_preview()
		_clear_wind_selection()
	if grid_view != null:
		grid_view.set_input_enabled(not locked)


func preview_hover(cell: Vector2i) -> void:
	if state != State.WAITING_INPUT or input_locked or logic == null:
		clear_preview()
		return
	if current_tier < 1 or not logic.is_empty(cell):
		clear_preview()
		return
	_hovered_cell = cell
	_has_hover = true
	var group: Array[Vector2i] = logic.preview_merge(cell, current_tier)
	grid_view.show_preview(cell, current_tier, group)


func clear_preview() -> void:
	_has_hover = false
	_hovered_cell = Vector2i(-1, -1)
	if grid_view != null:
		grid_view.clear_preview()


func _select_wind_animal(cell: Vector2i) -> void:
	if selected_cell == cell:
		_clear_wind_selection()
		return
	if logic == null or logic.is_empty(cell):
		return
	selected_cell = cell
	if grid_view != null:
		grid_view.set_wind_selection(cell)
	wind_selection_changed.emit(true)
	_emit_boost()


func _clear_wind_selection() -> void:
	var had_selection: bool = selected_cell.x >= 0
	selected_cell = Vector2i(-1, -1)
	if grid_view != null:
		grid_view.clear_wind_selection()
	if had_selection:
		wind_selection_changed.emit(false)
	_emit_boost()


func can_advance_level() -> bool:
	if state != State.WAITING_INPUT or input_locked or current_level >= 8:
		return false
	if current_level_config == null or current_level_config.is_infinite():
		return false
	return logic.score >= current_level_config.target_score


func can_place() -> bool:
	return state == State.WAITING_INPUT and not input_locked and logic != null


func can_undo() -> bool:
	return state == State.WAITING_INPUT and not input_locked and undo_available


func can_use_hold() -> bool:
	return state == State.WAITING_INPUT and not input_locked and not hold_used


func state_name() -> String:
	match state:
		State.WAITING_INPUT:
			return "WAITING_INPUT"
		State.RESOLVING:
			return "RESOLVING"
		State.RESETTING:
			return "RESETTING"
		_:
			return "UNKNOWN"


func _place_and_resolve(cell: Vector2i) -> void:
	_set_state(State.RESOLVING)
	_store_undo_snapshot()
	undo_available = true
	undo_state_changed.emit(false)
	hold_changed.emit(hold_tier, false)

	var placed_tier: int = current_tier
	if not logic.place_animal(cell, placed_tier):
		_set_state(State.WAITING_INPUT)
		return

	_play_pop()
	await grid_view.spawn_animal(cell, placed_tier, true)
	_audio_call("vibrate_land")
	logic.turn_count += 1

	var events: Array[Dictionary] = logic.resolve_merges(cell)
	await _play_merge_events(events)

	if events.is_empty():
		score_changed.emit(total_score, 0)
		_emit_progress()

	current_tier = next_tier
	next_tier = _roll_tier()
	hold_used = false
	queue_changed.emit(current_tier, next_tier)

	if logic.is_full():
		await _soft_reset()
		return

	_maybe_spawn_bonus()
	hold_changed.emit(hold_tier, true)
	undo_state_changed.emit(undo_available)
	_set_state(State.WAITING_INPUT)
	_emit_boost()
	_emit_progress()
	_save_game()


func _play_merge_events(events: Array) -> void:
	for value: Variant in events:
		var event: Dictionary = value as Dictionary
		var cascade_index: int = int(event["cascade_index"])
		var points: int = int(event["points"]) + int(event["clear_bonus"])
		var tier: int = int(event["tier"])
		var bonus_hit: bool = bool(event.get("bonus_hit", false))
		total_score += points
		if cascade_index > 0:
			combo_announced.emit(cascade_index, float(event["combo_multiplier"]),
				points, int(event["group_size"]))
		if bonus_hit:
			bonus_triggered.emit(points)
			_audio_call("play_bonus")
		_play_merge(cascade_index)
		if cascade_index > 0 or tier >= 6 or bonus_hit:
			_audio_call("vibrate_combo")
		else:
			_audio_call("vibrate_merge")
		await grid_view.play_merge_event(event)
		var melted: Array = event.get("melted_cells", []) as Array
		if not melted.is_empty():
			_audio_call("play_ice")
		grid_view.refresh_modifiers(logic.cell_modifiers)
		score_changed.emit(total_score, points)
		_emit_progress()
		_emit_boost()
		if cascade_index > 0:
			await get_tree().create_timer(0.06).timeout


func _maybe_spawn_bonus() -> void:
	if logic == null or logic.turn_count % 5 != 0:
		return
	var cell: Vector2i = logic.try_spawn_bonus(rng)
	if cell.x >= 0:
		grid_view.set_cell_modifier(cell, GridLogic.CellModifier.BONUS)
		_audio_call("play_bonus")


func _seed_winter_ice() -> void:
	if logic == null or current_level_config == null:
		return
	if current_level_config.season != "ЗИМА":
		return
	var count: int = rng.randi_range(2, 3)
	var cells: Array[Vector2i] = logic.seed_ice(rng, count)
	for cell: Vector2i in cells:
		grid_view.set_cell_modifier(cell, GridLogic.CellModifier.ICE)


func _emit_boost() -> void:
	var charge: int = logic.boost_charge if logic != null else 0
	var has_selection: bool = logic != null and selected_cell.x >= 0 \
		and logic.is_occupied(selected_cell) \
		and logic.get_modifier(selected_cell) != GridLogic.CellModifier.ICE
	var can_shift: bool = state == State.WAITING_INPUT and not input_locked \
		and charge >= GridLogic.SHIFT_COST and has_selection
	var can_buy: bool = state == State.WAITING_INPUT and not input_locked and charge < 100 and total_score >= 500
	boost_changed.emit(charge, can_shift, can_buy)


func _audio_call(method: String, argument: Variant = null) -> void:
	var manager: Node = get_node_or_null("/root/AudioManager")
	if manager == null or not manager.has_method(method):
		return
	if argument == null:
		manager.call(method)
	else:
		manager.call(method, argument)


func _undo_last_turn() -> void:
	if logic == null or grid_view == null:
		return
	_set_state(State.RESOLVING)
	logic.init_grid(previous_grid_size)
	logic.grid = previous_grid_state.duplicate(true)
	logic.cell_modifiers = previous_cell_modifiers.duplicate(true)
	logic.boost_charge = previous_boost_charge
	logic.turn_count = previous_turn_count
	logic.score = previous_score
	total_score = previous_total_score
	current_tier = previous_current_tier
	next_tier = previous_next_tier
	hold_tier = previous_hold_tier
	hold_used = previous_hold_used
	undo_available = false
	_clear_undo()
	clear_preview()
	score_changed.emit(total_score, 0)
	_emit_progress()
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, not hold_used)
	undo_state_changed.emit(false)
	grid_view.rebuild_from_grid(logic.grid)
	grid_view.refresh_modifiers(logic.cell_modifiers)
	_emit_boost()
	_set_state(State.WAITING_INPUT)
	_emit_progress()
	_save_game()


func _soft_reset() -> void:
	_set_state(State.RESETTING)
	clear_preview()
	_clear_wind_selection()
	undo_available = false
	undo_state_changed.emit(false)
	_clear_undo()
	hold_used = false
	hold_changed.emit(hold_tier, false)

	var animal_count: int = logic.total_animals()
	var bonus: int = 0
	for cell: Vector2i in logic.get_occupied_cells():
		bonus += tier_table.get_base_score(logic.get_tier(cell))
	logic.score += bonus
	total_score += bonus
	_play_reset()
	soft_reset_started.emit(animal_count, bonus)
	score_changed.emit(total_score, bonus)
	_emit_progress()
	await grid_view.animate_soft_reset()

	var kept_score: int = logic.score
	logic.reset()
	logic.score = kept_score
	grid_view.clear_modifiers()
	_seed_winter_ice()
	_maybe_spawn_bonus()
	_emit_boost()
	current_tier = _roll_tier()
	next_tier = _roll_tier()
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, true)
	_set_state(State.WAITING_INPUT)
	_emit_progress()
	_emit_boost()
	soft_reset_finished.emit()
	_save_game()


func _advance_level() -> void:
	_set_state(State.RESOLVING)
	clear_preview()
	_clear_wind_selection()
	undo_available = false
	undo_state_changed.emit(false)
	_clear_undo()
	var animal_count: int = logic.total_animals()
	var bonus: int = 0
	for cell: Vector2i in logic.get_occupied_cells():
		bonus += tier_table.get_base_score(logic.get_tier(cell))
	total_score += bonus
	var next_level: int = current_level + 1
	level_transition_started.emit(next_level, bonus, animal_count)
	_play_reset()
	await grid_view.animate_soft_reset()

	current_level = next_level
	current_level_config = levels.get_level(current_level)
	grid_view.clear_modifiers()
	logic.init_grid(current_level_config.grid_size)
	hold_used = false
	current_tier = _roll_tier()
	next_tier = _roll_tier()
	_apply_level(current_level_config, true)
	_seed_winter_ice()
	score_changed.emit(total_score, bonus)
	_emit_progress()
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, true)
	_set_state(State.WAITING_INPUT)
	_emit_progress()
	_emit_boost()
	soft_reset_finished.emit()
	_save_game()


func _apply_level(level: LevelConfig, animate_background: bool) -> void:
	current_level = level.level
	current_level_config = level
	level_changed.emit(level, animate_background)


func _roll_tier() -> int:
	return levels.roll_spawn_tier(current_level, rng)


func _emit_all(delta: int) -> void:
	score_changed.emit(total_score, delta)
	_emit_progress()
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, not hold_used)
	undo_state_changed.emit(undo_available)
	_emit_boost()


func _emit_progress() -> void:
	var target: int = 0
	if current_level_config != null:
		target = current_level_config.target_score
	level_progress_changed.emit(current_level, logic.score, target, total_score, can_advance_level())


func _load_saved_game() -> bool:
	var save_manager: Node = _save_manager()
	if save_manager == null:
		return false
	if not bool(save_manager.call("has_save")):
		return false
	var data: Dictionary = save_manager.call("load_game") as Dictionary
	if data.is_empty():
		return false
	var saved_level: int = int(data.get("current_level", 1))
	var saved_size: int = int(data.get("grid_size", 5))
	var saved_cells: Array = data.get("grid_cells", []) as Array
	var level: LevelConfig = levels.get_level(saved_level)
	if level == null:
		return false
	logic = GridLogic.new(tier_table, saved_size)
	if not logic.from_cells_array(saved_cells, saved_size):
		return false
	logic.score = int(data.get("level_score", 0))
	logic.boost_charge = clampi(int(data.get("boost_charge", 0)), 0, 100)
	logic.turn_count = int(data.get("turn_count", 0))
	total_score = int(data.get("total_score", 0))
	current_level = saved_level
	current_level_config = level
	current_tier = int(data.get("current_tier", 1))
	next_tier = int(data.get("next_tier", 1))
	hold_tier = int(data.get("hold_tier", 0))
	hold_used = not bool(data.get("can_hold", true))
	if data.has("cell_modifiers"):
		logic.from_modifiers_array(data.get("cell_modifiers", []) as Array, saved_size)
	_restore_undo(data.get("undo_snapshot", {}))
	grid_view.clear_board()
	_apply_level(level, false)
	grid_view.rebuild_from_grid(logic.grid)
	grid_view.refresh_modifiers(logic.cell_modifiers)
	_emit_all(0)
	_set_state(State.WAITING_INPUT)
	_emit_progress()
	_emit_boost()
	return true


func _restore_undo(value: Variant) -> void:
	_clear_undo()
	if not value is Dictionary:
		return
	var snapshot: Dictionary = value as Dictionary
	if snapshot.is_empty():
		return
	var undo_size: int = int(snapshot.get("grid_size", 0))
	if undo_size < GridLogic.MIN_SIZE or undo_size > GridLogic.MAX_SIZE:
		return
	var cells: Array = snapshot.get("grid_cells", []) as Array
	if cells.is_empty() or not _valid_undo_cells(cells, undo_size):
		return
	previous_grid_size = undo_size
	previous_grid_state = _cells_to_dict(cells, undo_size)
	if snapshot.has("cell_modifiers"):
		var modifiers: Array = snapshot.get("cell_modifiers", []) as Array
		if _valid_undo_modifiers(modifiers, undo_size):
			previous_cell_modifiers = _modifiers_to_dict(modifiers, undo_size)
		else:
			previous_cell_modifiers.clear()
	else:
		previous_cell_modifiers.clear()
	previous_boost_charge = clampi(int(snapshot.get("boost_charge", 0)), 0, 100)
	previous_turn_count = int(snapshot.get("turn_count", 0))
	previous_score = int(snapshot.get("level_score", 0))
	previous_total_score = int(snapshot.get("total_score", 0))
	previous_current_tier = int(snapshot.get("current_tier", current_tier))
	previous_next_tier = int(snapshot.get("next_tier", next_tier))
	previous_hold_tier = int(snapshot.get("hold_tier", hold_tier))
	previous_hold_used = not bool(snapshot.get("can_hold", true))
	undo_available = true


func _save_game() -> void:
	if logic == null:
		return
	var save_manager: Node = _save_manager()
	if save_manager == null:
		return
	var undo: Dictionary = {}
	if undo_available:
		undo = save_manager.call("make_snapshot",
			_cells_from_dict(previous_grid_state, previous_grid_size),
			previous_grid_size, previous_score, previous_total_score,
			previous_current_tier, previous_next_tier, previous_hold_tier,
			not previous_hold_used,
			_modifiers_from_dict(previous_cell_modifiers, previous_grid_size),
			previous_boost_charge, previous_turn_count) as Dictionary
	var data: Dictionary = {
		"version": 1,
		"current_level": current_level,
		"level_score": logic.score,
		"total_score": total_score,
		"grid_size": logic.size,
		"grid_cells": logic.to_cells_array(),
		"cell_modifiers": logic.to_modifiers_array(),
		"boost_charge": logic.boost_charge,
		"turn_count": logic.turn_count,
		"current_tier": current_tier,
		"next_tier": next_tier,
		"hold_tier": hold_tier,
		"can_hold": not hold_used,
		"undo_snapshot": undo,
	}
	save_manager.call("save_game", data)


func _store_undo_snapshot() -> void:
	previous_grid_state = logic.grid.duplicate(true)
	previous_grid_size = logic.size
	previous_cell_modifiers = logic.cell_modifiers.duplicate(true)
	previous_boost_charge = logic.boost_charge
	previous_turn_count = logic.turn_count
	previous_score = logic.score
	previous_total_score = total_score
	previous_current_tier = current_tier
	previous_next_tier = next_tier
	previous_hold_tier = hold_tier
	previous_hold_used = hold_used


func _clear_undo() -> void:
	previous_grid_state.clear()
	previous_cell_modifiers.clear()
	previous_grid_size = 5
	previous_boost_charge = 0
	previous_turn_count = 0
	previous_score = 0
	previous_total_score = 0
	previous_current_tier = 0
	previous_next_tier = 0
	previous_hold_tier = 0
	previous_hold_used = false
	undo_available = false


func _valid_undo_cells(cells: Array, grid_size: int) -> bool:
	if cells.size() != grid_size:
		return false
	for row_value: Variant in cells:
		if not row_value is Array:
			return false
		var row: Array = row_value as Array
		if row.size() != grid_size:
			return false
		for tier_value: Variant in row:
			var tier: int = int(tier_value)
			if tier < 0 or tier > 10:
				return false
	return true


func _valid_undo_modifiers(rows: Array, grid_size: int) -> bool:
	if rows.size() != grid_size:
		return false
	for row_value: Variant in rows:
		if not row_value is Array:
			return false
		var row: Array = row_value as Array
		if row.size() != grid_size:
			return false
		for value: Variant in row:
			var modifier: int = int(value)
			if modifier < 0 or modifier > 2:
				return false
	return true


func _modifiers_to_dict(rows: Array, grid_size: int) -> Dictionary:
	var parsed: Dictionary = {}
	for y: int in grid_size:
		var row: Array = rows[y] as Array
		for x: int in grid_size:
			var value: int = int(row[x])
			if value != 0:
				parsed[Vector2i(x, y)] = value
	return parsed


func _modifiers_from_dict(modifiers: Dictionary, grid_size: int) -> Array:
	var rows: Array = []
	for y: int in grid_size:
		var row: Array = []
		for x: int in grid_size:
			row.append(int(modifiers.get(Vector2i(x, y), 0)))
		rows.append(row)
	return rows


func _cells_to_dict(cells: Array, grid_size: int) -> Dictionary:
	var parsed: Dictionary = {}
	for y: int in grid_size:
		var row: Array = cells[y] as Array
		for x: int in grid_size:
			var tier: int = int(row[x])
			if tier > 0:
				parsed[Vector2i(x, y)] = tier
	if parsed.is_empty():
		return {}
	return parsed


func _cells_from_dict(grid: Dictionary, grid_size: int) -> Array:
	var rows: Array = []
	for y: int in grid_size:
		var row: Array = []
		for x: int in grid_size:
			row.append(int(grid.get(Vector2i(x, y), 0)))
		rows.append(row)
	return rows


func _save_manager() -> Node:
	return get_node_or_null("/root/SaveManager")


func _set_state(new_state: int) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)
	_emit_boost()


func _create_audio_players() -> void:
	_pop_player = _make_player("PopPlayer", "res://assets/audio/pop.wav", -8.0)
	_merge_player = _make_player("MergePlayer", "res://assets/audio/merge.wav", -6.0)
	_reset_player = _make_player("ResetPlayer", "res://assets/audio/whoosh.wav", -8.0)


func _make_player(player_name: String, path: String, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.volume_db = volume
	if ResourceLoader.exists(path):
		player.stream = load(path) as AudioStream
	add_child(player)
	return player


func _play_pop() -> void:
	_audio_call("play_pop")


func _play_merge(cascade_index: int) -> void:
	_audio_call("play_merge", cascade_index)


func _play_reset() -> void:
	_audio_call("play_reset")
