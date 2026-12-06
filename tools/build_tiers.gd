extends SceneTree
## One-shot project tool: rebuilds data/animal_tiers.tres with typed resources.
## Run: godot --headless --path . --script res://tools/build_tiers.gd

const TIER_SCRIPT := preload("res://scripts/animal_tier.gd")
const TABLE_SCRIPT := preload("res://scripts/animal_tier_table.gd")

const ROWS: Array[Dictionary] = [
	{"tier": 1, "name": "Bee", "model": "res://assets/models/animal-bee.glb", "color": "#FFC93C", "score": 10, "weight": 0.60},
	{"tier": 2, "name": "Chick", "model": "res://assets/models/animal-chick.glb", "color": "#FFE066", "score": 30, "weight": 0.30},
	{"tier": 3, "name": "Rabbit", "model": "res://assets/models/animal-bunny.glb", "color": "#F4EEE4", "score": 90, "weight": 0.10},
	{"tier": 4, "name": "Clownfish", "model": "res://assets/models/animal-fish.glb", "color": "#FF8A3D", "score": 250, "weight": 0.0},
	{"tier": 5, "name": "Penguin", "model": "res://assets/models/animal-penguin.glb", "color": "#4A6FA5", "score": 700, "weight": 0.0},
	{"tier": 6, "name": "Fox", "model": "res://assets/models/animal-fox.glb", "color": "#F2844B", "score": 2000, "weight": 0.0},
	{"tier": 7, "name": "Pig", "model": "res://assets/models/animal-pig.glb", "color": "#F7A8C4", "score": 5000, "weight": 0.0},
	{"tier": 8, "name": "Panda", "model": "res://assets/models/animal-panda.glb", "color": "#E8E8E8", "score": 12000, "weight": 0.0},
	{"tier": 9, "name": "Tiger", "model": "res://assets/models/animal-tiger.glb", "color": "#E9A13B", "score": 30000, "weight": 0.0},
	{"tier": 10, "name": "Lion", "model": "res://assets/models/animal-lion.glb", "color": "#D9902F", "score": 100000, "weight": 0.0},
]


func _init() -> void:
	var table: Resource = TABLE_SCRIPT.new()
	var tiers: Array[AnimalTier] = []
	for row: Dictionary in ROWS:
		var entry: AnimalTier = TIER_SCRIPT.new()
		entry.tier = int(row["tier"])
		entry.display_name = String(row["name"])
		entry.model_path = String(row["model"])
		entry.fallback_color = Color(String(row["color"]))
		entry.base_score = int(row["score"])
		entry.spawn_weight = float(row["weight"])
		tiers.append(entry)
	table.set("tiers", tiers)
	var result: Error = ResourceSaver.save(table, "res://data/animal_tiers.tres")
	if result == OK:
		print("Saved data/animal_tiers.tres (%d tiers)." % tiers.size())
		quit(0)
	else:
		printerr("Could not save tier table: %s" % error_string(result))
		quit(1)
