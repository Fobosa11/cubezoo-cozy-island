class_name GridTile
extends Node3D
## One grass tile with a generous Area3D click target and a small hover lift.

signal tile_pressed(cell: Vector2i)
signal tile_released(cell: Vector2i)
signal tile_hovered(cell: Vector2i)
signal tile_unhovered(cell: Vector2i)

@onready var grass: MeshInstance3D = $Grass
@onready var area: Area3D = $ClickArea
@onready var merge_ring: MeshInstance3D = $MergeRing
@onready var merge_glow: MeshInstance3D = $MergeGlow

var cell: Vector2i = Vector2i.ZERO
var occupied: bool = false
var input_enabled: bool = true

var _grass_material: StandardMaterial3D
var _hover_tween: Tween
var _base_grass_y: float = -0.06
var _hovered: bool = false
var _merge_highlight: bool = false


func _ready() -> void:
	area.input_event.connect(_on_area_input_event)
	area.mouse_entered.connect(_on_mouse_entered)
	area.mouse_exited.connect(_on_mouse_exited)
	_base_grass_y = grass.position.y
	var active: Material = grass.get_active_material(0)
	if active is StandardMaterial3D:
		_grass_material = (active as StandardMaterial3D).duplicate() as StandardMaterial3D
		grass.material_override = _grass_material


func setup(p_cell: Vector2i) -> void:
	cell = p_cell
	name = "Tile_%d_%d" % [cell.x, cell.y]


func set_occupied(value: bool) -> void:
	occupied = value
	if occupied:
		_hovered = false
		_update_highlight()


func set_merge_highlight(enabled: bool) -> void:
	_merge_highlight = enabled
	_update_highlight()


func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		_hovered = false
		_update_highlight()


func _on_area_input_event(_camera: Camera3D, event: InputEvent, _event_position: Vector3,
		_normal: Vector3, _shape_idx: int) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index != MOUSE_BUTTON_LEFT:
			return
		if mouse_event.pressed:
			get_viewport().set_input_as_handled()
			tile_pressed.emit(cell)
		else:
			tile_released.emit(cell)
	elif event is InputEventScreenTouch:
		var touch_event := event as InputEventScreenTouch
		if touch_event.index != 0:
			return
		if touch_event.pressed:
			get_viewport().set_input_as_handled()
			tile_pressed.emit(cell)
		else:
			tile_released.emit(cell)


func _on_mouse_entered() -> void:
	if occupied:
		return
	_hovered = true
	_update_highlight()
	tile_hovered.emit(cell)


func _on_mouse_exited() -> void:
	_hovered = false
	_update_highlight()
	tile_unhovered.emit(cell)


func _update_highlight() -> void:
	if merge_ring != null:
		merge_ring.visible = _merge_highlight
	if merge_glow != null:
		merge_glow.visible = _merge_highlight
	if _hover_tween != null:
		_hover_tween.kill()
	_hover_tween = create_tween().set_parallel(true)
	var lift: float = 0.0
	if _hovered and not _merge_highlight:
		lift = 0.045
	var target_y: float = _base_grass_y + lift
	_hover_tween.tween_property(grass, "position:y", target_y, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _grass_material != null:
		_hover_tween.tween_property(_grass_material, "emission_energy_multiplier",
			0.65 if _merge_highlight else (0.30 if _hovered else 0.0), 0.12)
		_hover_tween.tween_property(_grass_material, "emission",
			Color("#ffb35c") if _merge_highlight else Color("#bfff9a"), 0.12)
