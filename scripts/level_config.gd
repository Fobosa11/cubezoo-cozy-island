class_name LevelConfig
extends Resource
## One of the eight stage-6 locations.

@export var level: int = 1
@export var location: String = "ЯПОНИЯ"
@export var season: String = "ЛЕТО"
@export var background_path: String = ""
@export var grid_size: int = 5
@export var target_score: int = 2500
@export var spawn_weights: Array[float] = [0.70, 0.25, 0.05, 0.0, 0.0, 0.0]
@export var fallback_top: Color = Color("#7cd5e7")
@export var fallback_bottom: Color = Color("#f1d49b")
@export var tile_top_color: Color = Color("#86D68E")
@export var tile_base_color: Color = Color("#9A6B4A")
@export var grid_scale: float = 1.0
@export var grid_offset: Vector2 = Vector2.ZERO
@export var camera_size: float = 9.0


func display_title() -> String:
	return "УРОВЕНЬ %d • %s" % [level, location]


func season_title() -> String:
	return "%s · %s" % [location.capitalize(), season.capitalize()]


func is_infinite() -> bool:
	return target_score <= 0
