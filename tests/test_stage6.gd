extends RefCounted
## Stage 6 Step 1 tests: dynamic NxN grids, per-level spawn pools and JSON save.

const SAVE_TEST_PATH: String = "user://stage6_test_save.json"

var levels: LevelsConfig
var checks: int = 0
var failures: Array[String] = []


func _init() -> void:
	levels = LevelsConfig.create_default()


func run() -> bool:
	_test_levels_config()
	_test_dynamic_grids()
	_test_grid_serialization()
	_test_level_spawn_pools()
	_test_save_roundtrip()
	_test_corrupt_save()
	_print_summary()
	return failures.is_empty()


func _test_levels_config() -> void:
	_check(levels != null, "levels config is created")
	_check(levels.count() == 8, "levels config has eight levels")
	var sizes: Array[int] = []
	var targets: Array[int] = []
	for level: int in range(1, 9):
		var entry: LevelConfig = levels.get_level(level)
		_check(entry != null, "level %d exists" % level)
		if entry == null:
			continue
		sizes.append(entry.grid_size)
		targets.append(entry.target_score)
		_check(entry.spawn_weights.size() == 6, "level %d has six spawn weights" % level)
		_check(entry.background_path.begins_with("res://assets/backgrounds/"),
			"level %d points into backgrounds/" % level)
	_check(sizes == [5, 5, 6, 6, 7, 7, 8, 8], "grid sizes progress 5,5,6,6,7,7,8,8")
	_check(targets == [2500, 7500, 20000, 50000, 120000, 300000, 750000, 0],
		"level score thresholds match the spec")
	_check(levels.get_level(8).is_infinite(), "level 8 is the infinite endgame")
	_check(levels.get_level(1).display_title() == "УРОВЕНЬ 1 • ЯПОНИЯ",
		"display title includes level and location")


func _test_dynamic_grids() -> void:
	var logic := GridLogic.new(null, 6)
	_check(logic.size == 6, "GridLogic accepts a 6x6 board")
	_check(logic.grid.size() == 36, "6x6 board stores 36 cells")
	_check(logic.is_inside(Vector2i(5, 5)), "6x6 accepts bottom-right cell")
	_check(not logic.is_inside(Vector2i(6, 6)), "6x6 rejects out-of-range cell")
	logic.set_tier(Vector2i(1, 1), 1)
	logic.set_tier(Vector2i(3, 1), 1)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(2, 1), 1)
	_check(events.size() == 1 and logic.get_tier(Vector2i(2, 1)) == 2,
		"6x6 BFS merge works outside the old 5x5 bounds")

	logic.init_grid(8)
	_check(logic.size == 8, "GridLogic can resize to 8x8")
	_check(logic.grid.size() == 64, "8x8 board stores 64 cells")
	_check(logic.is_inside(Vector2i(7, 7)), "8x8 accepts bottom-right cell")
	_check(logic.count_empty() == 64, "8x8 board starts empty")
	logic.set_tier(Vector2i(6, 6), 1)
	logic.set_tier(Vector2i(7, 6), 1)
	var events8: Array[Dictionary] = logic.place_and_resolve(Vector2i(6, 7), 1)
	_check(events8.size() == 1 and logic.get_tier(Vector2i(6, 7)) == 2,
		"8x8 merge resolves in the far corner")

	var current_size: int = logic.size
	_check(not logic.init_grid(4), "init_grid rejects a 4x4 board")
	_check(not logic.init_grid(9), "init_grid rejects a 9x9 board")
	_check(logic.size == current_size, "invalid init_grid preserves the current size")


func _test_grid_serialization() -> void:
	var logic := GridLogic.new(null, 8)
	logic.set_tier(Vector2i(0, 0), 3)
	logic.set_tier(Vector2i(7, 7), 9)
	logic.score = 4321
	var cells: Array = logic.to_cells_array()
	_check(cells.size() == 8, "to_cells_array returns 8 rows")
	_check((cells[0] as Array).size() == 8, "to_cells_array rows have 8 cells")
	var restored := GridLogic.new(null, 5)
	_check(restored.from_cells_array(cells, 8), "from_cells_array accepts an 8x8 matrix")
	_check(restored.size == 8, "from_cells_array restores the grid size")
	_check(restored.get_tier(Vector2i(0, 0)) == 3, "serialized top-left tier survives")
	_check(restored.get_tier(Vector2i(7, 7)) == 9, "serialized bottom-right tier survives")
	_check(restored.get_tier(Vector2i(0, 7)) == 0, "serialized empty cells stay empty")

	var bad: Array = [[1, 2], [3, 4]]
	_check(not restored.from_cells_array(bad, 5), "from_cells_array rejects the wrong shape")


func _test_level_spawn_pools() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 602026
	for level_number: int in [1, 3, 5, 8]:
		var entry: LevelConfig = levels.get_level(level_number)
		var min_tier: int = 1
		var max_tier: int = 6
		while min_tier <= 6 and entry.spawn_weights[min_tier - 1] <= 0.0:
			min_tier += 1
		while max_tier >= 1 and entry.spawn_weights[max_tier - 1] <= 0.0:
			max_tier -= 1
		var counts: Dictionary = {}
		for i: int in 12000:
			var tier: int = levels.roll_spawn_tier(level_number, rng)
			counts[tier] = int(counts.get(tier, 0)) + 1
			if tier < min_tier or tier > max_tier:
				_check(false, "level %d rolled outside its pool" % level_number)
				break
		_check(not counts.has(0), "level %d never rolls tier 0" % level_number)
	var level1 := _roll_frequencies(1, 20000, 101)
	_check(absf(float(level1.get(1, 0.0)) - 0.70) < 0.02, "level 1 Tier 1 is ~70%")
	_check(absf(float(level1.get(2, 0.0)) - 0.25) < 0.02, "level 1 Tier 2 is ~25%")
	_check(absf(float(level1.get(3, 0.0)) - 0.05) < 0.02, "level 1 Tier 3 is ~5%")
	var level8 := _roll_frequencies(8, 20000, 202)
	_check(not level8.has(1) and not level8.has(2), "level 8 never spawns tiers 1-2")
	_check(float(level8.get(3, 0.0)) > 0.30 and float(level8.get(4, 0.0)) > 0.35,
		"level 8 is dominated by tiers 3-4")


func _test_save_roundtrip() -> void:
	var manager = load("res://scripts/save_manager.gd").new()
	var logic := GridLogic.new(null, 6)
	logic.set_tier(Vector2i(0, 0), 3)
	logic.set_tier(Vector2i(5, 5), 6)
	logic.score = 1234
	var cells: Array = logic.to_cells_array()
	var undo: Dictionary = manager.make_snapshot(cells, 6, 1000, 9400, 2, 4, 5, true)
	var data: Dictionary = {
		"version": 1,
		"current_level": 3,
		"level_score": 1234,
		"total_score": 9450,
		"grid_size": 6,
		"grid_cells": cells,
		"current_tier": 2,
		"next_tier": 4,
		"hold_tier": 5,
		"can_hold": true,
		"undo_snapshot": undo,
	}
	_check(manager.validate(data), "valid save passes schema validation")
	_check(manager.save_game(data, SAVE_TEST_PATH), "save_game writes JSON")
	_check(FileAccess.file_exists(SAVE_TEST_PATH), "save file exists in user://")
	var loaded: Dictionary = manager.load_game(SAVE_TEST_PATH)
	_check(not loaded.is_empty(), "load_game reads the JSON save")
	_check(int(loaded.get("current_level", 0)) == 3, "current_level survives JSON")
	_check(int(loaded.get("level_score", 0)) == 1234, "level_score survives JSON")
	_check(int(loaded.get("total_score", 0)) == 9450, "total_score survives JSON")
	_check(int(loaded.get("grid_size", 0)) == 6, "grid_size survives JSON")
	_check(int(loaded.get("hold_tier", 0)) == 5, "hold_tier survives JSON")
	_check(bool(loaded.get("can_hold", false)), "can_hold survives JSON")
	_check((loaded.get("grid_cells") as Array).size() == 6, "2D grid_cells survive JSON")
	var loaded_undo: Dictionary = loaded.get("undo_snapshot", {}) as Dictionary
	_check(int(loaded_undo.get("level_score", 0)) == 1000, "undo_snapshot survives JSON")
	_check(int(loaded_undo.get("current_tier", 0)) == 2, "undo snapshot keeps queue tiers")
	var restored := GridLogic.new(null, 5)
	_check(restored.from_cells_array(loaded["grid_cells"] as Array, 6),
		"loaded grid_cells restore into GridLogic")
	_check(restored.get_tier(Vector2i(0, 0)) == 3, "loaded grid keeps top-left pet")
	_check(restored.get_tier(Vector2i(5, 5)) == 6, "loaded grid keeps bottom-right pet")
	manager.clear_save(SAVE_TEST_PATH)
	manager.free()


func _test_corrupt_save() -> void:
	var manager = load("res://scripts/save_manager.gd").new()
	var file := FileAccess.open(SAVE_TEST_PATH, FileAccess.WRITE)
	file.store_string('{"version": 999, "current_level": 1}')
	file.close()
	_check(manager.load_game(SAVE_TEST_PATH).is_empty(), "schema-invalid JSON is rejected")
	var invalid: Dictionary = manager.default_data()
	invalid["grid_size"] = 9
	_check(not manager.validate(invalid), "schema rejects grid size 9")
	manager.clear_save(SAVE_TEST_PATH)
	manager.free()


func _roll_frequencies(level_number: int, rolls: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var counts: Dictionary = {}
	for i: int in rolls:
		var tier: int = levels.roll_spawn_tier(level_number, rng)
		counts[tier] = int(counts.get(tier, 0)) + 1
	var fractions: Dictionary = {}
	for tier: Variant in counts:
		fractions[tier] = float(counts[tier]) / float(rolls)
	return fractions


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  PASS  ", label)
	else:
		failures.append(label)
		print("  FAIL  ", label)


func _print_summary() -> void:
	print("")
	print("================================================")
	print("CubeZoo stage 6 tests: %d checks, %d failure(s)" % [checks, failures.size()])
	if not failures.is_empty():
		for failure: String in failures:
			print("  FAILED: ", failure)
		print("RESULT: FAIL")
	else:
		print("RESULT: PASS")
	print("================================================")
