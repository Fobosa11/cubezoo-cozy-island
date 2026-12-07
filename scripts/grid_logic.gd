class_name GridLogic
extends RefCounted
## Pure NxN merge logic (N = 5..8). No scene tree, UI or rendering dependencies.
##
## The board is a Dictionary[Vector2i, int], where 0 means empty and 1..10 is
## an animal tier. Every public operation is deterministic so the whole game
## can be verified with `godot --headless --script res://tests/run_tests.gd`.

const DEFAULT_SIZE: int = 5
const MIN_SIZE: int = 5
const MAX_SIZE: int = 8
const BOARD_SIZE: int = DEFAULT_SIZE
const EMPTY: int = 0
const MIN_TIER: int = 1
const MAX_TIER: int = 10
const TIER_10_BONUS: int = 50_000

const FALLBACK_SCORES: Array[int] = [10, 30, 90, 250, 700, 2000, 5000, 12000, 30000, 100000]

var grid: Dictionary = {}
var score: int = 0
var size: int = DEFAULT_SIZE
var tier_table: AnimalTierTable = null


func _init(table: AnimalTierTable = null, initial_size: int = DEFAULT_SIZE) -> void:
	tier_table = table
	init_grid(initial_size)


func init_grid(new_size: int) -> bool:
	## Rebuild the board at N x N. Invalid sizes are rejected without mutating
	## the current board, which makes level transitions safe.
	if new_size < MIN_SIZE or new_size > MAX_SIZE:
		return false
	size = new_size
	reset()
	return true


func reset() -> void:
	grid.clear()
	for y: int in size:
		for x: int in size:
			grid[Vector2i(x, y)] = EMPTY
	score = 0


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size and cell.y < size


func get_tier(cell: Vector2i) -> int:
	if not is_inside(cell):
		return EMPTY
	return int(grid.get(cell, EMPTY))


func is_empty(cell: Vector2i) -> bool:
	return is_inside(cell) and get_tier(cell) == EMPTY


func is_occupied(cell: Vector2i) -> bool:
	return is_inside(cell) and get_tier(cell) != EMPTY


func set_tier(cell: Vector2i, tier: int) -> bool:
	if not is_inside(cell) or tier < EMPTY or tier > MAX_TIER:
		return false
	grid[cell] = tier
	return true


func place_animal(cell: Vector2i, tier: int) -> bool:
	if tier < MIN_TIER or tier > MAX_TIER:
		return false
	if not is_empty(cell):
		return false
	grid[cell] = tier
	return true


func get_empty_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y: int in size:
		for x: int in size:
			var cell := Vector2i(x, y)
			if get_tier(cell) == EMPTY:
				result.append(cell)
	return result


func get_occupied_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y: int in size:
		for x: int in size:
			var cell := Vector2i(x, y)
			if get_tier(cell) != EMPTY:
				result.append(cell)
	return result


func is_full() -> bool:
	return get_empty_cells().is_empty()


func total_animals() -> int:
	return get_occupied_cells().size()


func find_group(start_cell: Vector2i) -> Array[Vector2i]:
	## BFS across the 4 orthogonal neighbours with the same tier.
	var start_tier: int = get_tier(start_cell)
	var result: Array[Vector2i] = []
	if start_tier == EMPTY:
		return result

	var visited: Dictionary = {start_cell: true}
	var queue: Array[Vector2i] = [start_cell]
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		result.append(current)
		for neighbour: Vector2i in _orthogonal_neighbours(current):
			if visited.has(neighbour):
				continue
			if get_tier(neighbour) != start_tier:
				continue
			visited[neighbour] = true
			queue.append(neighbour)
	return result


func preview_merge(cell: Vector2i, tier: int) -> Array[Vector2i]:
	## Read-only preview of the BFS group that WOULD form if `tier` were placed
	## at `cell`. The grid is never modified. Empty means "no merge".
	var result: Array[Vector2i] = []
	if tier < MIN_TIER or tier > MAX_TIER:
		return result
	if not is_empty(cell):
		return result

	var visited: Dictionary = {cell: true}
	var queue: Array[Vector2i] = [cell]
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		result.append(current)
		for neighbour: Vector2i in _orthogonal_neighbours(current):
			if visited.has(neighbour):
				continue
			if get_tier(neighbour) != tier:
				continue
			visited[neighbour] = true
			queue.append(neighbour)
	if result.size() >= 3:
		return result
	var no_merge: Array[Vector2i] = []
	return no_merge


func would_merge(cell: Vector2i, tier: int) -> bool:
	return not preview_merge(cell, tier).is_empty()


func swap_hold(current_tier: int, held_tier: int) -> Dictionary:
	## Pure basket transaction shared by GameManager and tests.
	## - held == 0: current moves to the basket and the queue supplies a new
	##   current pet (needs_next = true).
	## - held > 0: current and held swap (needs_next = false).
	if current_tier < MIN_TIER or current_tier > MAX_TIER:
		return {
			"valid": false,
			"current_tier": current_tier,
			"hold_tier": held_tier,
			"needs_next": false,
		}
	if held_tier >= MIN_TIER and held_tier <= MAX_TIER:
		return {
			"valid": true,
			"current_tier": held_tier,
			"hold_tier": current_tier,
			"needs_next": false,
		}
	return {
		"valid": true,
		"current_tier": EMPTY,
		"hold_tier": current_tier,
		"needs_next": true,
	}


func resolve_merges(start_cell: Vector2i, initial_multiplier: float = 1.0) -> Array[Dictionary]:
	## Resolve the placement at `start_cell`, including chain reactions.
	##
	## Each returned event describes one cascade and is sufficient for both the
	## view and the score UI:
	##   tier, group, group_size, anchor, combo_multiplier, cascade_index,
	##   points, clear_bonus, spawned_tier, score_after
	var events: Array[Dictionary] = []
	var anchor: Vector2i = start_cell
	var combo: float = initial_multiplier
	var cascade_index: int = 0

	while true:
		var tier: int = get_tier(anchor)
		if tier == EMPTY:
			break
		var group: Array[Vector2i] = find_group(anchor)
		if group.size() < 3:
			break

		for cell: Vector2i in group:
			grid[cell] = EMPTY

		var group_size: int = group.size()
		var base_score: int = _base_score(tier)
		var points: int = roundi(float(base_score) * float(group_size) * combo)
		score += points

		var clear_bonus: int = 0
		var spawned_tier: int = 0
		if tier < MAX_TIER:
			spawned_tier = tier + 1
			grid[anchor] = spawned_tier
		else:
			clear_bonus = TIER_10_BONUS
			score += clear_bonus

		events.append({
			"tier": tier,
			"group": group.duplicate(),
			"group_size": group_size,
			"anchor": anchor,
			"combo_multiplier": combo,
			"cascade_index": cascade_index,
			"points": points,
			"clear_bonus": clear_bonus,
			"spawned_tier": spawned_tier,
			"score_after": score,
		})

		combo += 0.5
		cascade_index += 1
		if spawned_tier == 0:
			break

	return events


func place_and_resolve(cell: Vector2i, tier: int) -> Array[Dictionary]:
	if not place_animal(cell, tier):
		return []
	return resolve_merges(cell)


func snapshot() -> Dictionary:
	return {
		"grid": grid.duplicate(true),
		"score": score,
		"size": size,
	}


func restore(snapshot_data: Dictionary) -> bool:
	if not snapshot_data.has("grid") or not snapshot_data.has("score"):
		return false
	var saved_size: int = int(snapshot_data.get("size", size))
	if saved_size < MIN_SIZE or saved_size > MAX_SIZE:
		return false
	var saved_grid: Dictionary = snapshot_data["grid"] as Dictionary
	for y: int in saved_size:
		for x: int in saved_size:
			var cell := Vector2i(x, y)
			if not saved_grid.has(cell):
				return false
	size = saved_size
	grid = saved_grid.duplicate(true)
	score = int(snapshot_data["score"])
	return true


func to_cells_array() -> Array:
	## JSON-friendly N x N matrix. Row-major: [y][x].
	var rows: Array = []
	for y: int in size:
		var row: Array = []
		for x: int in size:
			row.append(get_tier(Vector2i(x, y)))
		rows.append(row)
	return rows


func from_cells_array(cells: Array, new_size: int = -1) -> bool:
	var target_size: int = new_size if new_size > 0 else cells.size()
	if target_size < MIN_SIZE or target_size > MAX_SIZE:
		return false
	if cells.size() != target_size:
		return false
	var parsed: Dictionary = {}
	for y: int in target_size:
		var row: Variant = cells[y]
		if not row is Array:
			return false
		var row_array: Array = row as Array
		if row_array.size() != target_size:
			return false
		for x: int in target_size:
			var tier: int = int(row_array[x])
			if tier < EMPTY or tier > MAX_TIER:
				return false
			parsed[Vector2i(x, y)] = tier
	size = target_size
	grid = parsed
	score = 0
	return true


func count_empty() -> int:
	return size * size - total_animals()


func _base_score(tier: int) -> int:
	if tier_table != null:
		var value: int = tier_table.get_base_score(tier)
		if value > 0:
			return value
	if tier >= MIN_TIER and tier <= FALLBACK_SCORES.size():
		return FALLBACK_SCORES[tier - 1]
	return 0


func _orthogonal_neighbours(cell: Vector2i) -> Array[Vector2i]:
	return [
		cell + Vector2i.UP,
		cell + Vector2i.DOWN,
		cell + Vector2i.LEFT,
		cell + Vector2i.RIGHT,
	]
