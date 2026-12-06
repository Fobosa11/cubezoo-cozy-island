class_name AnimalTierTable
extends Resource
## Progression table loaded from res://data/animal_tiers.tres.

const MIN_TIER: int = 1
const MAX_TIER: int = 10

@export var tiers: Array[AnimalTier] = []


func get_tier(level: int) -> AnimalTier:
	for entry: AnimalTier in tiers:
		if entry != null and entry.tier == level:
			return entry
	return null


func get_base_score(level: int) -> int:
	var entry: AnimalTier = get_tier(level)
	return entry.base_score if entry != null else 0


func get_display_name(level: int) -> String:
	var entry: AnimalTier = get_tier(level)
	return entry.display_name if entry != null else "?"


func get_model_path(level: int) -> String:
	var entry: AnimalTier = get_tier(level)
	return entry.model_path if entry != null else ""


func get_fallback_color(level: int) -> Color:
	var entry: AnimalTier = get_tier(level)
	return entry.fallback_color if entry != null else Color.WHITE


func roll_spawn_tier(rng: RandomNumberGenerator) -> int:
	var total_weight: float = 0.0
	for entry: AnimalTier in tiers:
		if entry != null and entry.spawn_weight > 0.0:
			total_weight += entry.spawn_weight
	if total_weight <= 0.0:
		return MIN_TIER
	var roll: float = rng.randf_range(0.0, total_weight)
	var running: float = 0.0
	for entry: AnimalTier in tiers:
		if entry == null or entry.spawn_weight <= 0.0:
			continue
		running += entry.spawn_weight
		if roll <= running:
			return clampi(entry.tier, MIN_TIER, MAX_TIER)
	return MIN_TIER
