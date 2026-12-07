class_name GridView
extends Node3D
## 3D presentation of the pure GridLogic board.

signal cell_pressed(cell: Vector2i)
signal cell_hovered(cell: Vector2i)
signal cell_hover_ended

const TILE_SCENE: PackedScene = preload("res://scenes/tile.tscn")
const ANIMAL_SCENE: PackedScene = preload("res://scenes/animal.tscn")
const TILE_PITCH: float = 0.70
const TILE_TOP_Y: float = 0.5

@onready var tiles_root: Node3D = $Tiles
@onready var animals_root: Node3D = $Animals

var tier_table: AnimalTierTable
var grid_size: int = 5
var tiles: Dictionary = {}
var animals: Dictionary = {}
var input_enabled: bool = true
var _last_press_msec: int = -1000
var _last_activation_msec: int = -1000
var _pressed_cell: Vector2i = Vector2i(-1, -1)
var _ghost_root: Node3D
var _ghost_unit: AnimalUnit
var _ghost_cell: Vector2i = Vector2i(-1, -1)
var _ghost_tier: int = 0
var _highlight_cells: Array[Vector2i] = []
var _idle_countdown: float = 3.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if tier_table == null:
		tier_table = load("res://data/animal_tiers.tres") as AnimalTierTable
	_rng.randomize()
	_ghost_root = Node3D.new()
	_ghost_root.name = "GhostPreview"
	add_child(_ghost_root)
	_idle_countdown = _rng.randf_range(2.5, 4.0)
	_build_tiles()


func build_grid(new_size: int) -> void:
	## Rebuild the visible grid when a level changes its NxN size.
	if new_size < GridLogic.MIN_SIZE or new_size > GridLogic.MAX_SIZE:
		return
	if new_size == grid_size and not tiles.is_empty():
		return
	clear_board()
	clear_preview()
	for tile: GridTile in tiles.values():
		tile.queue_free()
	tiles.clear()
	grid_size = new_size
	_build_tiles()


func apply_calibration(scale_value: float) -> void:
	scale = Vector3.ONE * scale_value


func apply_tile_theme(top_color: Color, base_color: Color) -> void:
	for tile: GridTile in tiles.values():
		tile.apply_theme(top_color, base_color)


func _process(delta: float) -> void:
	if animals.is_empty():
		_idle_countdown = _rng.randf_range(2.5, 4.0)
		return
	_idle_countdown -= delta
	if _idle_countdown > 0.0:
		return
	_idle_countdown = _rng.randf_range(2.5, 4.0)
	var units: Array[AnimalUnit] = []
	for unit: AnimalUnit in animals.values():
		if is_instance_valid(unit) and not unit.is_busy():
			units.append(unit)
	if not units.is_empty():
		units.pick_random().play_idle_micro()


func _build_tiles() -> void:
	for y: int in grid_size:
		for x: int in grid_size:
			var cell := Vector2i(x, y)
			var tile: GridTile = TILE_SCENE.instantiate() as GridTile
			tiles_root.add_child(tile)
			tile.position = cell_to_world(cell)
			tile.setup(cell)
			tile.tile_pressed.connect(_on_tile_pressed)
			tile.tile_released.connect(_on_tile_released)
			tile.tile_hovered.connect(_on_tile_hovered)
			tile.tile_unhovered.connect(_on_tile_unhovered)
			tiles[cell] = tile


func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(
		float(cell.x - (grid_size - 1) * 0.5) * TILE_PITCH,
		TILE_TOP_Y,
		float(cell.y - (grid_size - 1) * 0.5) * TILE_PITCH
	)


func _on_tile_pressed(cell: Vector2i) -> void:
	if not input_enabled:
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_press_msec < 45:
		return
	_last_press_msec = now
	_pressed_cell = cell
	cell_hovered.emit(cell)


func _on_tile_released(cell: Vector2i) -> void:
	if not input_enabled:
		_pressed_cell = Vector2i(-1, -1)
		cell_hover_ended.emit()
		return
	var was_pressed: bool = _pressed_cell == cell
	_pressed_cell = Vector2i(-1, -1)
	cell_hover_ended.emit()
	if not was_pressed:
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_activation_msec < 120:
		return
	_last_activation_msec = now
	cell_pressed.emit(cell)


func _on_tile_hovered(cell: Vector2i) -> void:
	if not input_enabled:
		return
	cell_hovered.emit(cell)


func _on_tile_unhovered(_cell: Vector2i) -> void:
	if _pressed_cell != Vector2i(-1, -1):
		return
	cell_hover_ended.emit()


func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		clear_preview()
		_pressed_cell = Vector2i(-1, -1)
	for tile: GridTile in tiles.values():
		tile.set_input_enabled(enabled)


func show_preview(cell: Vector2i, tier: int, group: Array[Vector2i]) -> void:
	if not input_enabled or tier < 1:
		return
	if _ghost_unit == null or _ghost_cell != cell or _ghost_tier != tier:
		_clear_ghost()
		var unit: AnimalUnit = ANIMAL_SCENE.instantiate() as AnimalUnit
		_ghost_root.add_child(unit)
		unit.position = cell_to_world(cell)
		var entry: AnimalTier = tier_table.get_tier(tier) if tier_table != null else null
		unit.setup(tier, entry.model_path if entry != null else "",
			entry.fallback_color if entry != null else Color.WHITE)
		unit.set_ghost(true)
		_ghost_unit = unit
		_ghost_cell = cell
		_ghost_tier = tier
	set_merge_preview(group)


func clear_preview() -> void:
	_clear_ghost()
	for cell: Vector2i in _highlight_cells:
		var tile: GridTile = tiles.get(cell) as GridTile
		if tile != null:
			tile.set_merge_highlight(false)
		var unit: AnimalUnit = get_animal(cell)
		if unit != null:
			unit.set_merge_highlight(false)
	_highlight_cells.clear()


func set_merge_preview(group: Array[Vector2i]) -> void:
	for cell: Vector2i in _highlight_cells:
		var old_tile: GridTile = tiles.get(cell) as GridTile
		if old_tile != null:
			old_tile.set_merge_highlight(false)
		var old_unit: AnimalUnit = get_animal(cell)
		if old_unit != null:
			old_unit.set_merge_highlight(false)
	_highlight_cells.clear()
	if group.size() < 3:
		return
	for cell: Vector2i in group:
		var tile: GridTile = tiles.get(cell) as GridTile
		if tile != null:
			tile.set_merge_highlight(true)
		var unit: AnimalUnit = get_animal(cell)
		if unit != null and unit != _ghost_unit:
			unit.set_merge_highlight(true)
		_highlight_cells.append(cell)


func preview_visible() -> bool:
	return _ghost_unit != null and is_instance_valid(_ghost_unit)


func preview_cell() -> Vector2i:
	return _ghost_cell


func highlighted_cells() -> Array[Vector2i]:
	return _highlight_cells.duplicate()


func _clear_ghost() -> void:
	if _ghost_unit != null and is_instance_valid(_ghost_unit):
		_ghost_unit.queue_free()
	_ghost_unit = null
	_ghost_cell = Vector2i(-1, -1)
	_ghost_tier = 0


func get_animal(cell: Vector2i) -> AnimalUnit:
	return animals.get(cell) as AnimalUnit


func spawn_animal(cell: Vector2i, tier: int, animate_drop: bool = false) -> AnimalUnit:
	if animals.has(cell):
		return animals[cell] as AnimalUnit
	var unit: AnimalUnit = ANIMAL_SCENE.instantiate() as AnimalUnit
	animals_root.add_child(unit)
	unit.position = cell_to_world(cell)
	unit.name = "Animal_%d_%d_T%d" % [cell.x, cell.y, tier]
	var entry: AnimalTier = tier_table.get_tier(tier)
	var model_path: String = entry.model_path if entry != null else ""
	var fallback_color: Color = entry.fallback_color if entry != null else Color.WHITE
	unit.setup(tier, model_path, fallback_color)
	animals[cell] = unit
	_set_tile_occupied(cell, true)
	if animate_drop:
		await unit.animate_drop()
	else:
		unit.start_idle()
	return unit


func spawn_animal_popping(cell: Vector2i, tier: int) -> AnimalUnit:
	var unit: AnimalUnit = await spawn_animal(cell, tier, false)
	await unit.animate_pop_in()
	return unit


func play_merge_event(event: Dictionary) -> void:
	## Animate every consumed animal pulling into the anchor, then pop the
	## resulting tier at the anchor (if this was not a tier-10 clear).
	var anchor: Vector2i = event["anchor"] as Vector2i
	var group: Array = event["group"] as Array
	var target: Vector3 = cell_to_world(anchor)
	var pulled: int = 0
	for value: Variant in group:
		var cell: Vector2i = value
		var unit: AnimalUnit = get_animal(cell)
		if unit == null:
			continue
		unit.animate_merge_to(target)
		pulled += 1
	if pulled > 0:
		await get_tree().create_timer(0.15).timeout

	for value: Variant in group:
		var cell: Vector2i = value
		var unit: AnimalUnit = get_animal(cell)
		if unit == null:
			continue
		animals.erase(cell)
		_set_tile_occupied(cell, false)
		unit.queue_free()

	var spawned_tier: int = int(event.get("spawned_tier", 0))
	if spawned_tier > 0:
		await spawn_animal_popping(anchor, spawned_tier)


func rebuild_from_grid(grid: Dictionary) -> void:
	clear_board()
	for y: int in grid_size:
		for x: int in grid_size:
			var cell := Vector2i(x, y)
			var tier: int = int(grid.get(cell, 0))
			if tier > 0:
				spawn_animal(cell, tier, false)


func clear_board() -> void:
	for unit: AnimalUnit in animals.values():
		if is_instance_valid(unit):
			unit.queue_free()
	animals.clear()
	for tile: GridTile in tiles.values():
		tile.set_occupied(false)


func animate_soft_reset() -> void:
	var units: Array[AnimalUnit] = []
	for unit: AnimalUnit in animals.values():
		if is_instance_valid(unit):
			units.append(unit)
	animals.clear()
	for tile: GridTile in tiles.values():
		tile.set_occupied(false)
	var index: int = 0
	for unit: AnimalUnit in units:
		unit.animate_fly_away(float(index) * 0.025)
		index += 1
	await get_tree().create_timer(0.78 + float(units.size()) * 0.025).timeout
	for unit: AnimalUnit in units:
		if is_instance_valid(unit):
			unit.queue_free()


func _set_tile_occupied(cell: Vector2i, occupied: bool) -> void:
	var tile: GridTile = tiles.get(cell) as GridTile
	if tile != null:
		tile.set_occupied(occupied)
