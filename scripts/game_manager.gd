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

var previous_grid_state: Dictionary = {}
var previous_grid_size: int = 5
var previous_score: int = 0
var previous_total_score: int = 0
var previous_current_tier: int = 0
var previous_next_tier: int = 0
var previous_hold_tier: int = 0
var previous_hold_used: bool = false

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
	current_level_config = levels.get_level(1)
	hold_tier = 0
	hold_used = false
	undo_available = false
	input_locked = false
	_clear_undo()
	current_tier = _roll_tier()
	next_tier = _roll_tier()
	grid_view.clear_board()
	_apply_level(current_level_config, false)
	_emit_all(0)
	_set_state(State.WAITING_INPUT)
	_emit_progress()
	_save_game()


func request_place(cell: Vector2i) -> void:
	if state != State.WAITING_INPUT or input_locked:
		return
	if logic == null or not logic.is_empty(cell) or current_tier < 1:
		return
	clear_preview()
	_place_and_resolve(cell)


func request_hold() -> void:
	if state != State.WAITING_INPUT or input_locked or hold_used:
		return
	if logic == null or current_tier < 1:
		return
	clear_preview()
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
	_undo_last_turn()


func request_next_level() -> void:
	if state != State.WAITING_INPUT or input_locked:
		return
	if not can_advance_level():
		return
	_advance_level()


func request_reset_progress() -> void:
	if state != State.WAITING_INPUT:
		return
	input_locked = true
	clear_preview()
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

	var events: Array[Dictionary] = logic.resolve_merges(cell)
	for event: Dictionary in events:
		var cascade_index: int = int(event["cascade_index"])
		var points: int = int(event["points"]) + int(event["clear_bonus"])
		total_score += points
		if cascade_index > 0:
			combo_announced.emit(cascade_index, float(event["combo_multiplier"]),
				points, int(event["group_size"]))
		_play_merge(cascade_index)
		await grid_view.play_merge_event(event)
		score_changed.emit(total_score, points)
		_emit_progress()
		if cascade_index > 0:
			await get_tree().create_timer(0.06).timeout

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

	hold_changed.emit(hold_tier, true)
	undo_state_changed.emit(undo_available)
	_set_state(State.WAITING_INPUT)
	_emit_progress()
	_save_game()


func _undo_last_turn() -> void:
	if logic == null or grid_view == null:
		return
	_set_state(State.RESOLVING)
	logic.init_grid(previous_grid_size)
	logic.grid = previous_grid_state.duplicate(true)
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
	_set_state(State.WAITING_INPUT)
	_emit_progress()
	_save_game()


func _soft_reset() -> void:
	_set_state(State.RESETTING)
	clear_preview()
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
	current_tier = _roll_tier()
	next_tier = _roll_tier()
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, true)
	_set_state(State.WAITING_INPUT)
	_emit_progress()
	soft_reset_finished.emit()
	_save_game()


func _advance_level() -> void:
	_set_state(State.RESOLVING)
	clear_preview()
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
	logic.init_grid(current_level_config.grid_size)
	hold_used = false
	current_tier = _roll_tier()
	next_tier = _roll_tier()
	_apply_level(current_level_config, true)
	score_changed.emit(total_score, bonus)
	_emit_progress()
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, true)
	_set_state(State.WAITING_INPUT)
	_emit_progress()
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
	total_score = int(data.get("total_score", 0))
	current_level = saved_level
	current_level_config = level
	current_tier = int(data.get("current_tier", 1))
	next_tier = int(data.get("next_tier", 1))
	hold_tier = int(data.get("hold_tier", 0))
	hold_used = not bool(data.get("can_hold", true))
	_restore_undo(data.get("undo_snapshot", {}))
	grid_view.clear_board()
	_apply_level(level, false)
	grid_view.rebuild_from_grid(logic.grid)
	_emit_all(0)
	_set_state(State.WAITING_INPUT)
	_emit_progress()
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
			not previous_hold_used) as Dictionary
	var data: Dictionary = {
		"version": 1,
		"current_level": current_level,
		"level_score": logic.score,
		"total_score": total_score,
		"grid_size": logic.size,
		"grid_cells": logic.to_cells_array(),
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
	previous_score = logic.score
	previous_total_score = total_score
	previous_current_tier = current_tier
	previous_next_tier = next_tier
	previous_hold_tier = hold_tier
	previous_hold_used = hold_used


func _clear_undo() -> void:
	previous_grid_state.clear()
	previous_grid_size = 5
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
	if _pop_player != null and _pop_player.stream != null:
		_pop_player.pitch_scale = rng.randf_range(0.94, 1.06)
		_pop_player.play()


func _play_merge(cascade_index: int) -> void:
	if _merge_player != null and _merge_player.stream != null:
		_merge_player.pitch_scale = 1.0 + 0.08 * float(cascade_index)
		_merge_player.play()


func _play_reset() -> void:
	if _reset_player != null and _reset_player.stream != null:
		_reset_player.pitch_scale = 0.9
		_reset_player.play()
