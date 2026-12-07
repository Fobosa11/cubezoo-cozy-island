class_name GridTile
extends Node3D
## Transparent 3D hit target over the painted board. Only the glow/ring meshes
## are visible; the ground itself lives in the background art.

signal tile_pressed(cell: Vector2i)
signal tile_released(cell: Vector2i)
signal tile_hovered(cell: Vector2i)
signal tile_unhovered(cell: Vector2i)

@onready var area: Area3D = $ClickArea
@onready var base: MeshInstance3D = $Base
@onready var grass: MeshInstance3D = $Grass
@onready var cell_top: MeshInstance3D = $CellTop
@onready var merge_ring: MeshInstance3D = $MergeRing
@onready var merge_glow: MeshInstance3D = $MergeGlow
@onready var hover_glow: MeshInstance3D = $HoverGlow
@onready var bonus_glow: MeshInstance3D = $BonusGlow
@onready var bonus_petal: Sprite3D = $BonusPetal
@onready var ice_rim: MeshInstance3D = $IceRim

var cell: Vector2i = Vector2i.ZERO
var occupied: bool = false
var input_enabled: bool = true

var _hovered: bool = false
var _merge_highlight: bool = false
var _bonus_tween: Tween
var _cap_material: StandardMaterial3D
var _top_color: Color = Color("#86D68E")
var modifier: int = 0


func _ready() -> void:
	area.input_event.connect(_on_area_input_event)
	area.mouse_entered.connect(_on_mouse_entered)
	area.mouse_exited.connect(_on_mouse_exited)
	_update_highlight()


func setup(p_cell: Vector2i) -> void:
	cell = p_cell
	name = "Tile_%d_%d" % [cell.x, cell.y]


func apply_theme(top_color: Color, base_color: Color) -> void:
	var top_material := StandardMaterial3D.new()
	top_material.albedo_color = top_color
	top_material.roughness = 0.92
	grass.material_override = top_material
	var cap_material := StandardMaterial3D.new()
	cap_material.albedo_color = top_color
	cap_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cap_material = cap_material
	_top_color = top_color
	cell_top.material_override = cap_material
	var base_material := StandardMaterial3D.new()
	base_material.albedo_color = base_color
	base_material.roughness = 1.0
	base.material_override = base_material


func set_occupied(value: bool) -> void:
	occupied = value
	if occupied:
		_hovered = false
	_update_highlight()


func set_merge_highlight(enabled: bool) -> void:
	_merge_highlight = enabled
	_update_highlight()


func set_modifier(value: int) -> void:
	modifier = value
	bonus_glow.visible = false
	ice_rim.visible = modifier == GridLogic.CellModifier.ICE
	if _cap_material != null:
		match modifier:
			GridLogic.CellModifier.BONUS:
				_cap_material.albedo_color = Color("#F28AB6")
			GridLogic.CellModifier.ICE:
				_cap_material.albedo_color = Color("#BFEAF7")
			_:
				_cap_material.albedo_color = _top_color
	if _bonus_tween != null:
		_bonus_tween.kill()
		_bonus_tween = null
	bonus_petal.visible = false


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
	if occupied or not input_enabled:
		return
	_hovered = true
	_update_highlight()
	tile_hovered.emit(cell)


func _on_mouse_exited() -> void:
	_hovered = false
	_update_highlight()
	tile_unhovered.emit(cell)


func _update_highlight() -> void:
	hover_glow.visible = _hovered and not _merge_highlight and input_enabled
	merge_glow.visible = _merge_highlight
	merge_ring.visible = _merge_highlight
