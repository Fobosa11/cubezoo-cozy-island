class_name BackgroundLayer
extends CanvasLayer
## Full-bleed static location art. Two TextureRects cross-fade on level change.
## If a background file is missing, a season-coloured gradient keeps the game
## playable without ever showing a black screen.

var _root: Control
var _a: TextureRect
var _b: TextureRect
var _front: TextureRect
var _back: TextureRect
var _tween: Tween
var current_level: int = 0


func _ready() -> void:
	layer = -10
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_a = _make_rect()
	_b = _make_rect()
	_b.visible = false
	_root.add_child(_a)
	_root.add_child(_b)
	_front = _a
	_back = _b


func show_level(entry: LevelConfig, animate: bool = true) -> void:
	if entry == null:
		return
	current_level = entry.level
	var texture: Texture2D = _texture_for(entry)
	if not animate or _front.texture == null:
		_front.texture = texture
		_front.modulate = Color.WHITE
		_front.visible = true
		_back.visible = false
		return
	if _tween != null:
		_tween.kill()
	_back.texture = texture
	_back.modulate = Color(1, 1, 1, 0)
	_back.visible = true
	_back.move_to_front()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_back, "modulate:a", 1.0, 0.55) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_front, "modulate:a", 0.0, 0.55) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.set_parallel(false)
	_tween.tween_callback(func() -> void:
		_front.visible = false
		_front.modulate = Color.WHITE
		var swap := _front
		_front = _back
		_back = swap
	)


func _texture_for(entry: LevelConfig) -> Texture2D:
	if ResourceLoader.exists(entry.background_path):
		var texture: Texture2D = load(entry.background_path) as Texture2D
		if texture != null:
			return texture
	return _gradient_for(entry)


func _gradient_for(entry: LevelConfig) -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, entry.fallback_top)
	gradient.set_color(1, entry.fallback_bottom)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 360
	texture.height = 640
	texture.fill = GradientTexture2D.FILL_LINEAR
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	return texture


func _make_rect() -> TextureRect:
	var rect := TextureRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	return rect
