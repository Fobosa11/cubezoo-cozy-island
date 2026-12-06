class_name CameraController
extends Camera3D
## Standard 5x5 game framing plus an orbit/zoom "Island" inspection mode.

signal explore_mode_changed(exploring: bool)

const GAME_SIZE: float = 11.6
const GAME_TARGET := Vector3(0.0, 0.65, 0.0)
const GAME_YAW: float = 45.0
const GAME_PITCH: float = 40.0
const EXPLORE_SIZE: float = 16.0
const EXPLORE_TARGET := Vector3(0.0, 0.9, 0.0)
const MIN_ZOOM: float = 9.0
const MAX_ZOOM: float = 24.0
const ORBIT_DISTANCE: float = 16.0

var exploring: bool = false

var _target: Vector3 = GAME_TARGET
var _yaw: float = deg_to_rad(GAME_YAW)
var _pitch: float = deg_to_rad(GAME_PITCH)
var _tween: Tween
var _dragging: bool = false
var _touches: Dictionary = {}
var _pinch_distance: float = 0.0


func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	current = true
	far = 100.0
	size = GAME_SIZE
	_apply_view()


func toggle_explore() -> void:
	set_explore(not exploring)


func set_explore(enabled: bool) -> void:
	if exploring == enabled:
		return
	exploring = enabled
	_dragging = false
	_touches.clear()
	var from: Dictionary = _view_state()
	var to: Dictionary = {
		"target": EXPLORE_TARGET if enabled else GAME_TARGET,
		"yaw": _yaw if enabled else deg_to_rad(GAME_YAW),
		"pitch": _pitch if enabled else deg_to_rad(GAME_PITCH),
		"size": EXPLORE_SIZE if enabled else GAME_SIZE,
	}
	if not enabled:
		to["yaw"] = deg_to_rad(GAME_YAW)
		to["pitch"] = deg_to_rad(GAME_PITCH)
	_start_view_tween(from, to, 0.5)
	explore_mode_changed.emit(exploring)


func _start_view_tween(from: Dictionary, to: Dictionary, duration: float) -> Tween:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(_interpolate_view.bind(from, to), 0.0, 1.0, duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	return _tween


func _interpolate_view(t: float, from: Dictionary, to: Dictionary) -> void:
	_target = (from["target"] as Vector3).lerp(to["target"] as Vector3, t)
	_yaw = lerp_angle(float(from["yaw"]), float(to["yaw"]), t)
	_pitch = lerpf(float(from["pitch"]), float(to["pitch"]), t)
	size = lerpf(float(from["size"]), float(to["size"]), t)
	_apply_view()


func _view_state() -> Dictionary:
	return {
		"target": _target,
		"yaw": _yaw,
		"pitch": _pitch,
		"size": size,
	}


func _apply_view() -> void:
	var direction := Vector3(
		sin(_yaw) * cos(_pitch),
		sin(_pitch),
		cos(_yaw) * cos(_pitch)
	)
	position = _target + direction * ORBIT_DISTANCE
	look_at(_target, Vector3.UP)


func _input(event: InputEvent) -> void:
	if not exploring:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mouse.pressed
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_UP and mouse.pressed:
			_zoom(-0.8)
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse.pressed:
			_zoom(0.8)
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		_orbit(-motion.relative.x * 0.006, motion.relative.y * 0.004)
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
		else:
			_touches.erase(touch.index)
		if _touches.size() == 2:
			_pinch_distance = _two_touch_distance()
		else:
			_pinch_distance = 0.0
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _touches.size() == 2:
			_touches[drag.index] = drag.position
			var distance: float = _two_touch_distance()
			if _pinch_distance > 0.0 and distance > 0.0:
				_zoom((_pinch_distance - distance) * 0.035)
			_pinch_distance = distance
		else:
			_touches[drag.index] = drag.position
			_orbit(-drag.relative.x * 0.007, drag.relative.y * 0.0045)


func _orbit(delta_yaw: float, delta_pitch: float) -> void:
	_yaw += delta_yaw
	_pitch = clampf(_pitch + delta_pitch, deg_to_rad(16.0), deg_to_rad(68.0))
	_apply_view()


func _zoom(amount: float) -> void:
	size = clampf(size + amount, MIN_ZOOM, MAX_ZOOM)
	_apply_view()


func _two_touch_distance() -> float:
	var values: Array = _touches.values()
	if values.size() < 2:
		return 0.0
	var first: Vector2 = values[0]
	var second: Vector2 = values[1]
	return first.distance_to(second)
