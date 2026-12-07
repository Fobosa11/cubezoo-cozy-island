class_name CameraController
extends Camera3D
## Fixed 2.5D isometric camera. LevelConfig drives zoom and a screen-space
## offset so each NxN board can be aligned with the painted podium.

const ISO_PITCH: float = deg_to_rad(35.264)
const ISO_YAW: float = deg_to_rad(45.0)
const TARGET := Vector3(0.0, 0.55, 0.0)
const DISTANCE: float = 18.0
const BASE_VIEWPORT_HEIGHT: float = 1280.0

var level_config: LevelConfig


func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	current = true
	far = 100.0
	_apply_iso()


func apply_level(entry: LevelConfig, grid_scale: float = 1.0) -> void:
	level_config = entry
	if entry == null:
		return
	size = entry.camera_size
	_apply_offset(entry.grid_offset, size)
	_apply_iso()


func set_calibration(offset: Vector2, zoom: float, grid_scale: float) -> void:
	size = zoom
	_apply_offset(offset, size)
	_apply_iso()
	if level_config != null:
		level_config.grid_offset = offset
		level_config.camera_size = zoom
		level_config.grid_scale = grid_scale


func screen_offset_to_world(offset_px: Vector2, zoom: float) -> Vector2:
	var units_per_pixel: float = zoom / BASE_VIEWPORT_HEIGHT
	return offset_px * units_per_pixel


func _apply_offset(offset_px: Vector2, zoom: float) -> void:
	var offset: Vector2 = screen_offset_to_world(offset_px, zoom)
	h_offset = -offset.x
	v_offset = offset.y


func _apply_iso() -> void:
	var direction := Vector3(
		sin(ISO_YAW) * cos(ISO_PITCH),
		sin(ISO_PITCH),
		cos(ISO_YAW) * cos(ISO_PITCH)
	)
	position = TARGET + direction * DISTANCE
	look_at(TARGET, Vector3.UP)
