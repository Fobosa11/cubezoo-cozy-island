class_name LevelsConfig
extends Resource
## The eight stage-6 locations. This is a Resource script so a designer can
## instantiate it in the editor, while create_default() keeps the shipped table
## exactly in sync with the spec.

@export var levels: Array[LevelConfig] = []

const LEVEL_COUNT: int = 8
const BG_DIR: String = "res://assets/backgrounds/"


static func create_default() -> LevelsConfig:
	var config := LevelsConfig.new()
	config.levels = [
		_level(1, "ЯПОНИЯ", "ЛЕТО", "jp_01_summer.png", 5, 2500,
			[0.70, 0.25, 0.05, 0.0, 0.0, 0.0], "#7cd5e7", "#f1d49b", 1.0),
		_level(2, "ЯПОНИЯ", "САКУРА", "jp_02_sakura.png", 5, 7500,
			[0.45, 0.40, 0.15, 0.0, 0.0, 0.0], "#f4b7c8", "#f5dfcf", 1.0),
		_level(3, "ЯПОНИЯ", "ОСЕНЬ", "jp_03_autumn.png", 6, 20000,
			[0.25, 0.45, 0.25, 0.05, 0.0, 0.0], "#d99a49", "#f0cc86", 0.8333333),
		_level(4, "ЯПОНИЯ", "ЗИМА", "jp_04_winter.png", 6, 50000,
			[0.15, 0.35, 0.35, 0.15, 0.0, 0.0], "#aecbe0", "#e8eef2", 0.8333333),
		_level(5, "СРЕДНЕВЕКОВЬЕ", "ЛЕТО", "md_01_summer.png", 7, 120000,
			[0.0, 0.40, 0.40, 0.15, 0.05, 0.0], "#8bd1ec", "#8ec26d", 0.7142857),
		_level(6, "СРЕДНЕВЕКОВЬЕ", "САКУРА", "md_02_sakura.png", 7, 300000,
			[0.0, 0.25, 0.45, 0.20, 0.10, 0.0], "#d5c3eb", "#f1c3ca", 0.7142857),
		_level(7, "СРЕДНЕВЕКОВЬЕ", "ОСЕНЬ", "md_03_autumn.png", 8, 750000,
			[0.0, 0.15, 0.40, 0.30, 0.15, 0.0], "#d08a41", "#b85a30", 0.625),
		_level(8, "СРЕДНЕВЕКОВЬЕ", "ЗИМА", "md_04_winter.png", 8, 0,
			[0.0, 0.0, 0.35, 0.40, 0.20, 0.05], "#9fbcd4", "#e6eef7", 0.625),
	]
	config.levels[0].grid_offset = Vector2(0, 26)
	config.levels[1].grid_offset = Vector2(0, 26)
	config.levels[2].grid_offset = Vector2(8, 24)
	config.levels[3].grid_offset = Vector2(8, 28)
	config.levels[4].grid_offset = Vector2(16, 18)
	config.levels[5].grid_offset = Vector2(4, 20)
	config.levels[6].grid_offset = Vector2(6, 18)
	config.levels[7].grid_offset = Vector2(2, 18)
	# Stage 7 calibration: grow the projected diamond by ~18% so it touches
	# the painted podium's inner border for every N.
	for entry: LevelConfig in config.levels:
		entry.grid_scale *= 1.18
	return config


static func _level(level: int, location: String, season: String, bg: String,
		grid_size: int, target: int, weights: Array, top: String, bottom: String,
		scale: float) -> LevelConfig:
	var entry := LevelConfig.new()
	entry.level = level
	entry.location = location
	entry.season = season
	entry.background_path = BG_DIR + bg
	entry.grid_size = grid_size
	entry.target_score = target
	entry.spawn_weights.clear()
	for weight: Variant in weights:
		entry.spawn_weights.append(float(weight))
	while entry.spawn_weights.size() < 6:
		entry.spawn_weights.append(0.0)
	entry.fallback_top = Color(top)
	entry.fallback_bottom = Color(bottom)
	if season == "ЗИМА":
		entry.tile_top_color = Color("#E9F1F4")
		entry.tile_base_color = Color("#8493A0")
	elif season == "ОСЕНЬ":
		entry.tile_top_color = Color("#D9C05A")
		entry.tile_base_color = Color("#8A5B38")
	elif season == "САКУРА":
		entry.tile_top_color = Color("#B7E2A6")
		entry.tile_base_color = Color("#A97C6D")
	else:
		entry.tile_top_color = Color("#86D68E")
		entry.tile_base_color = Color("#9A6B4A")
	if location == "СРЕДНЕВЕКОВЬЕ" and season != "ОСЕНЬ" and season != "ЗИМА":
		entry.tile_base_color = Color("#918F80")
	entry.grid_scale = scale
	entry.camera_size = 9.8
	entry.grid_offset = Vector2.ZERO
	return entry


func get_level(level_number: int) -> LevelConfig:
	var index: int = clampi(level_number, 1, LEVEL_COUNT) - 1
	if index >= 0 and index < levels.size():
		return levels[index]
	return null


func count() -> int:
	return levels.size()


func is_max_level(level_number: int) -> bool:
	return level_number >= LEVEL_COUNT


func roll_spawn_tier(level_number: int, rng: RandomNumberGenerator) -> int:
	var entry: LevelConfig = get_level(level_number)
	if entry == null:
		return 1
	var total: float = 0.0
	for weight: float in entry.spawn_weights:
		total += maxf(weight, 0.0)
	if total <= 0.0:
		return 1
	var roll: float = rng.randf_range(0.0, total)
	var running: float = 0.0
	for index: int in entry.spawn_weights.size():
		var weight: float = entry.spawn_weights[index]
		if weight <= 0.0:
			continue
		running += weight
		if roll <= running:
			return clampi(index + 1, 1, 6)
	return 1


func target_for(level_number: int) -> int:
	var entry: LevelConfig = get_level(level_number)
	return entry.target_score if entry != null else 0
