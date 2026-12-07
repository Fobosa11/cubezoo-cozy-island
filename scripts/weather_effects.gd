class_name WeatherEffects
extends CanvasLayer
## Seasonal ambient particles above the 2.5D scene and below the HUD.

const WEATHER_DIR: String = "res://assets/effects/weather/"

var _particles: CPUParticles2D
var _fallback: Texture2D
var _current: String = ""


func _ready() -> void:
	layer = 5
	_fallback = _make_fallback_dot()
	_particles = CPUParticles2D.new()
	_particles.name = "SeasonParticles"
	_particles.emitting = false
	_particles.amount = 24
	_particles.lifetime = 8.0
	_particles.preprocess = 3.0
	_particles.local_coords = false
	_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_particles.emission_rect_extents = Vector2(360, 30)
	_particles.position = Vector2(360, 35)
	_particles.direction = Vector2(0, 1)
	_particles.spread = 25.0
	_particles.gravity = Vector2(4, 24)
	_particles.initial_velocity_min = 18.0
	_particles.initial_velocity_max = 42.0
	_particles.angular_velocity_min = -45.0
	_particles.angular_velocity_max = 45.0
	_particles.scale_amount_min = 0.22
	_particles.scale_amount_max = 0.48
	_particles.texture = _fallback
	add_child(_particles)


func set_level(level: LevelConfig) -> void:
	if level == null or _particles == null:
		return
	var key: String = level.season
	if key == _current:
		return
	_current = key
	_configure(key)
	_particles.restart()
	_particles.emitting = true


func _configure(season: String) -> void:
	# Reset to a common falling-particle baseline.
	_particles.amount = 24
	_particles.lifetime = 9.0
	_particles.preprocess = 3.0
	_particles.position = Vector2(360, 35)
	_particles.emission_rect_extents = Vector2(370, 30)
	_particles.direction = Vector2(0, 1)
	_particles.spread = 24.0
	_particles.gravity = Vector2(4, 24)
	_particles.initial_velocity_min = 18.0
	_particles.initial_velocity_max = 42.0
	_particles.angular_velocity_min = -60.0
	_particles.angular_velocity_max = 60.0
	_particles.scale_amount_min = 0.25
	_particles.scale_amount_max = 0.55
	_particles.color = Color.WHITE

	match season:
		"САКУРА":
			_particles.texture = _texture("petal_1.png")
			_particles.amount = 20
			_particles.lifetime = 5.5
			_particles.direction = Vector2(0.5, 1)
			_particles.spread = 22.0
			_particles.gravity = Vector2(12, 22)
			_particles.scale_amount_min = 0.16
			_particles.scale_amount_max = 0.35
		"ОСЕНЬ":
			_particles.texture = _texture("leaf_1.png")
			_particles.amount = 18
			_particles.lifetime = 6.0
			_particles.direction = Vector2(0.25, 1)
			_particles.spread = 30.0
			_particles.gravity = Vector2(8, 20)
			_particles.scale_amount_min = 0.18
			_particles.scale_amount_max = 0.4
		"ЗИМА":
			_particles.texture = _texture("snow_1.png")
			_particles.amount = 30
			_particles.lifetime = 6.0
			_particles.spread = 28.0
			_particles.gravity = Vector2(2, 12)
			_particles.scale_amount_min = 0.15
			_particles.scale_amount_max = 0.4
			_particles.color = Color(0.88, 0.97, 1.0, 0.9)
		_:
			# Summer: floating fireflies instead of a falling emitter.
			_particles.texture = _texture("firefly.png")
			_particles.amount = 18
			_particles.lifetime = 4.5
			_particles.preprocess = 4.0
			_particles.position = Vector2(360, 600)
			_particles.emission_rect_extents = Vector2(340, 480)
			_particles.direction = Vector2(0, -1)
			_particles.spread = 180.0
			_particles.gravity = Vector2(0, 0)
			_particles.initial_velocity_min = 4.0
			_particles.initial_velocity_max = 16.0
			_particles.angular_velocity_min = 0.0
			_particles.angular_velocity_max = 0.0
			_particles.scale_amount_min = 0.10
			_particles.scale_amount_max = 0.3
			_particles.color = Color(1.0, 0.86, 0.48, 0.9)


func _texture(file_name: String) -> Texture2D:
	var path: String = WEATHER_DIR + file_name
	if ResourceLoader.exists(path):
		var texture: Texture2D = load(path) as Texture2D
		if texture != null:
			return texture
	return _fallback


func _make_fallback_dot() -> Texture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0.95))
	gradient.set_color(1, Color(1, 1, 1, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 16
	texture.height = 16
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture
