class_name GameManager
extends Node
## Turn state machine, queue, score, undo and soft reset.
##
## GridLogic owns the truth. GridView only animates it. This node coordinates
## those two and exposes signals so the HUD stays a passive observer.

signal state_changed(new_state: int)
signal score_changed(score: int, delta: int)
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
var rng := RandomNumberGenerator.new()

var current_tier: int = 0
var next_tier: int = 0
var undo_available: bool = false
var hold_tier: int = 0
var hold_used: bool = false
var input_locked: bool = false

# Explicit names requested by the spec; they are the one-step rollback memory.
var previous_grid_state: Dictionary = {}
var previous_score: int = 0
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


func configure(view: GridView) -> void:
	grid_view = view
	tier_table = load("res://data/animal_tiers.tres") as AnimalTierTable
	if tier_table == null:
		push_error("Could not load data/animal_tiers.tres")
		return
	logic = GridLogic.new(tier_table)
	rng.randomize()
	if not grid_view.cell_hovered.is_connected(preview_hover):
		grid_view.cell_hovered.connect(preview_hover)
	if not grid_view.cell_hover_ended.is_connected(clear_preview):
		grid_view.cell_hover_ended.connect(clear_preview)
	_start_session()


func _start_session() -> void:
	logic.reset()
	grid_view.clear_board()
	current_tier = tier_table.roll_spawn_tier(rng)
	next_tier = tier_table.roll_spawn_tier(rng)
	hold_tier = 0
	hold_used = false
	input_locked = false
	undo_available = false
	previous_grid_state.clear()
	previous_score = 0
	previous_current_tier = 0
	previous_next_tier = 0
	previous_hold_tier = 0
	previous_hold_used = false
	clear_preview()
	score_changed.emit(0, 0)
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, true)
	undo_state_changed.emit(false)
	_set_state(State.WAITING_INPUT)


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
	if current_tier < 1:
		clear_preview()
		return
	if not logic.is_empty(cell):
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


func request_place(cell: Vector2i) -> void:
	if state != State.WAITING_INPUT or input_locked:
		return
	if logic == null or tier_table == null:
		return
	if not logic.is_empty(cell):
		return
	if current_tier < 1:
		return
	clear_preview()
	_place_and_resolve(cell)


func request_hold() -> void:
	if state != State.WAITING_INPUT or input_locked or hold_used:
		return
	if logic == null or tier_table == null or current_tier < 1:
		return
	clear_preview()
	var result: Dictionary = logic.swap_hold(current_tier, hold_tier)
	if not bool(result["valid"]):
		return
	hold_tier = int(result["hold_tier"])
	if bool(result["needs_next"]):
		current_tier = next_tier
		next_tier = tier_table.roll_spawn_tier(rng)
	else:
		current_tier = int(result["current_tier"])
	hold_used = true
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, false)


func request_undo() -> void:
	if state != State.WAITING_INPUT or not undo_available or input_locked:
		return
	if previous_grid_state.is_empty():
		return
	clear_preview()
	_undo_last_turn()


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
		if cascade_index > 0:
			combo_announced.emit(cascade_index, float(event["combo_multiplier"]),
				points, int(event["group_size"]))
		_play_merge(cascade_index)
		await grid_view.play_merge_event(event)
		score_changed.emit(int(event["score_after"]), points)
		if cascade_index > 0:
			await get_tree().create_timer(0.06).timeout

	if events.is_empty():
		score_changed.emit(logic.score, 0)

	current_tier = next_tier
	next_tier = tier_table.roll_spawn_tier(rng)
	hold_used = false
	queue_changed.emit(current_tier, next_tier)

	if logic.is_full():
		await _soft_reset()
		return

	hold_changed.emit(hold_tier, true)
	undo_state_changed.emit(undo_available)
	_set_state(State.WAITING_INPUT)


func _undo_last_turn() -> void:
	if logic == null or grid_view == null:
		return
	_set_state(State.RESOLVING)
	logic.grid = previous_grid_state.duplicate(true)
	logic.score = previous_score
	current_tier = previous_current_tier
	next_tier = previous_next_tier
	hold_tier = previous_hold_tier
	hold_used = previous_hold_used
	undo_available = false
	previous_grid_state.clear()
	clear_preview()
	score_changed.emit(logic.score, 0)
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, not hold_used)
	undo_state_changed.emit(false)
	await grid_view.rebuild_from_grid(logic.grid)
	_set_state(State.WAITING_INPUT)


func _store_undo_snapshot() -> void:
	previous_grid_state = logic.grid.duplicate(true)
	previous_score = logic.score
	previous_current_tier = current_tier
	previous_next_tier = next_tier
	previous_hold_tier = hold_tier
	previous_hold_used = hold_used


func _soft_reset() -> void:
	_set_state(State.RESETTING)
	clear_preview()
	undo_available = false
	undo_state_changed.emit(false)
	previous_grid_state.clear()
	hold_used = false
	hold_changed.emit(hold_tier, false)

	var animal_count: int = logic.total_animals()
	var bonus: int = 0
	for cell: Vector2i in logic.get_occupied_cells():
		bonus += tier_table.get_base_score(logic.get_tier(cell))
	logic.score += bonus
	_play_reset()
	soft_reset_started.emit(animal_count, bonus)
	score_changed.emit(logic.score, bonus)
	await grid_view.animate_soft_reset()

	var kept_score: int = logic.score
	logic.reset()
	logic.score = kept_score
	current_tier = tier_table.roll_spawn_tier(rng)
	next_tier = tier_table.roll_spawn_tier(rng)
	queue_changed.emit(current_tier, next_tier)
	hold_changed.emit(hold_tier, true)
	_set_state(State.WAITING_INPUT)
	soft_reset_finished.emit()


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


func can_place() -> bool:
	return state == State.WAITING_INPUT and not input_locked and logic != null


func can_undo() -> bool:
	return state == State.WAITING_INPUT and not input_locked and undo_available and not previous_grid_state.is_empty()


func can_use_hold() -> bool:
	return state == State.WAITING_INPUT and not input_locked and not hold_used
