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
var _frame: MultiMeshInstance3D
var _frame_material: StandardMaterial3D
var _selection_ring: MeshInstance3D
var _selection_tween: Tween
var _selected_cell: Vector2i = Vector2i(-1, -1)
var _shadows: Dictionary = {}
var _shadow_material: StandardMaterial3D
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
	_init_visual_materials()
	_build_selection_ring()
	_idle_countdown = _rng.randf_range(2.5, 4.0)
	_build_tiles()


func _build_selection_ring() -> void:
	_selection_ring = MeshInstance3D.new()
	_selection_ring.name = "WindSelection"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.37
	ring.outer_radius = 0.47
	ring.rings = 48
	ring.ring_segments = 5
	_selection_ring.mesh = ring
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.38, 1.0, 0.82, 0.95)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = Color(0.35, 1.0, 0.78, 1.0)
	material.emission_energy_multiplier = 1.0
	_selection_ring.material_override = material
	_selection_ring.scale = Vector3(1.0, 0.3, 1.0)
	_selection_ring.visible = false
	_selection_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_selection_ring)


func set_wind_selection(cell: Vector2i) -> void:
	if _selection_ring == null:
		return
	clear_wind_selection()
	_selected_cell = cell
	var tile: GridTile = tiles.get(cell) as GridTile
	if tile != null:
		tile.set_merge_highlight(true)
	_selection_ring.position = cell_to_world(cell)
	_selection_ring.position.y = TILE_TOP_Y + 0.055
	_selection_ring.visible = true
	if _selection_tween != null:
		_selection_tween.kill()
	_selection_ring.scale = Vector3(1.0, 0.3, 1.0)
	_selection_tween = create_tween().set_loops()
	_selection_tween.tween_property(_selection_ring, "scale", Vector3(1.1, 0.36, 1.1), 0.55) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_selection_tween.tween_property(_selection_ring, "scale", Vector3(1.0, 0.3, 1.0), 0.55) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func clear_wind_selection() -> void:
	if _selection_tween != null:
		_selection_tween.kill()
		_selection_tween = null
	if _selection_ring != null:
		_selection_ring.visible = false
	if _selected_cell.x >= 0:
		var tile: GridTile = tiles.get(_selected_cell) as GridTile
		if tile != null:
			tile.set_merge_highlight(false)
	_selected_cell = Vector2i(-1, -1)


func build_grid(new_size: int) -> void:
	## Rebuild the visible grid when a level changes its NxN size.
	if new_size < GridLogic.MIN_SIZE or new_size > GridLogic.MAX_SIZE:
		return
	if new_size == grid_size and not tiles.is_empty():
		return
	clear_board()
	clear_preview()
	clear_wind_selection()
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
	call_deferred("_reapply_tile_theme", top_color, base_color)
	if _frame_material != null:
		_frame_material.albedo_color = Color(
			top_color.r * 0.45 + 0.55,
			top_color.g * 0.45 + 0.55,
			top_color.b * 0.45 + 0.55,
			0.55
		)


func _reapply_tile_theme(top_color: Color, base_color: Color) -> void:
	for tile: GridTile in tiles.values():
		tile.apply_theme(top_color, base_color)


func _init_visual_materials() -> void:
	_frame_material = StandardMaterial3D.new()
	_frame_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_frame_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_frame_material.albedo_color = Color(0.95, 0.98, 0.85, 0.72)
	_frame_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0.34))
	gradient.set_color(1, Color(0, 0, 0, 0.0))
	var shadow_texture := GradientTexture2D.new()
	shadow_texture.gradient = gradient
	shadow_texture.width = 64
	shadow_texture.height = 64
	shadow_texture.fill = GradientTexture2D.FILL_RADIAL
	shadow_texture.fill_from = Vector2(0.5, 0.5)
	shadow_texture.fill_to = Vector2(1.0, 0.5)
	_shadow_material = StandardMaterial3D.new()
	_shadow_material.albedo_texture = shadow_texture
	_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shadow_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED


func _build_frame() -> void:
	if _frame != null:
		_frame.queue_free()
	_frame = MultiMeshInstance3D.new()
	_frame.name = "CubeLattice"
	_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_frame.material_override = _frame_material

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var lattice := MultiMesh.new()
	lattice.transform_format = MultiMesh.TRANSFORM_3D
	lattice.mesh = box
	lattice.instance_count = grid_size * grid_size * 8
	var index: int = 0
	var half: float = 0.32
	var height: float = 0.18
	var thickness: float = 0.014
	for y: int in grid_size:
		for x: int in grid_size:
			var center := cell_to_world(Vector2i(x, y))
			center.y = TILE_TOP_Y
			var top_edges: Array[Transform3D] = [
				Transform3D(Basis().scaled(Vector3(thickness, thickness, half * 2.0)), center + Vector3(0, 0, -half)),
				Transform3D(Basis().scaled(Vector3(thickness, thickness, half * 2.0)), center + Vector3(0, 0, half)),
				Transform3D(Basis().scaled(Vector3(half * 2.0, thickness, thickness)), center + Vector3(-half, 0, 0)),
				Transform3D(Basis().scaled(Vector3(half * 2.0, thickness, thickness)), center + Vector3(half, 0, 0)),
				Transform3D(Basis().scaled(Vector3(thickness, height, thickness)), center + Vector3(-half, -height * 0.5, -half)),
				Transform3D(Basis().scaled(Vector3(thickness, height, thickness)), center + Vector3(half, -height * 0.5, -half)),
				Transform3D(Basis().scaled(Vector3(thickness, height, thickness)), center + Vector3(-half, -height * 0.5, half)),
				Transform3D(Basis().scaled(Vector3(thickness, height, thickness)), center + Vector3(half, -height * 0.5, half)),
			]
			for edge: Transform3D in top_edges:
				lattice.set_instance_transform(index, edge)
				index += 1
	_frame.multimesh = lattice
	add_child(_frame)


func set_cell_modifier(cell: Vector2i, modifier: int) -> void:
	var tile: GridTile = tiles.get(cell) as GridTile
	if tile != null:
		tile.set_modifier(modifier)


func refresh_modifiers(modifiers: Dictionary) -> void:
	for cell: Vector2i in tiles.keys():
		set_cell_modifier(cell, int(modifiers.get(cell, GridLogic.CellModifier.NONE)))


func clear_modifiers() -> void:
	for tile: GridTile in tiles.values():
		tile.set_modifier(GridLogic.CellModifier.NONE)


func animate_shift(moved: Array) -> void:
	## Slide animals one cell while keeping the logic already updated.
	for value: Variant in moved:
		var move: Dictionary = value as Dictionary
		var from: Vector2i = move["from"]
		var to: Vector2i = move["to"]
		var unit: AnimalUnit = get_animal(from)
		if unit == null:
			continue
		animals.erase(from)
		animals[to] = unit
		_set_tile_occupied(from, false)
		_set_tile_occupied(to, true)
		var shadow: MeshInstance3D = _shadows.get(from) as MeshInstance3D
		if shadow != null:
			_shadows.erase(from)
			_shadows[to] = shadow
			var shadow_target: Vector3 = cell_to_world(to)
			shadow_target.y = TILE_TOP_Y + 0.014
			var shadow_tween: Tween = create_tween()
			shadow_tween.tween_property(shadow, "position", shadow_target, 0.18) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var tween: Tween = create_tween()
		tween.tween_property(unit, "position", cell_to_world(to), 0.18) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not moved.is_empty():
		await get_tree().create_timer(0.18).timeout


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
	_spawn_shadow(cell)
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
		_remove_shadow(cell)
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
	clear_shadows()
	for tile: GridTile in tiles.values():
		tile.set_occupied(false)


func animate_soft_reset() -> void:
	var units: Array[AnimalUnit] = []
	for unit: AnimalUnit in animals.values():
		if is_instance_valid(unit):
			units.append(unit)
	animals.clear()
	clear_shadows()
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


func _spawn_shadow(cell: Vector2i) -> void:
	if _shadows.has(cell):
		return
	var shadow := MeshInstance3D.new()
	shadow.name = "Shadow_%d_%d" % [cell.x, cell.y]
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.56, 0.56)
	shadow.mesh = plane
	shadow.material_override = _shadow_material
	shadow.position = cell_to_world(cell)
	shadow.position.y = TILE_TOP_Y + 0.014
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	_shadows[cell] = shadow


func _remove_shadow(cell: Vector2i) -> void:
	var shadow: MeshInstance3D = _shadows.get(cell) as MeshInstance3D
	if shadow != null:
		_shadows.erase(cell)
		shadow.queue_free()


func clear_shadows() -> void:
	for shadow: MeshInstance3D in _shadows.values():
		if is_instance_valid(shadow):
			shadow.queue_free()
	_shadows.clear()
