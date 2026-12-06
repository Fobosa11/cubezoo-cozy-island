extends RefCounted
## Pure logic test suite. No scene tree needed.

var table: AnimalTierTable
var checks: int = 0
var failures: Array[String] = []


func _init() -> void:
	table = load("res://data/animal_tiers.tres") as AnimalTierTable


func run() -> bool:
	_test_tier_table()
	_test_single_merge()
	_test_l_shape_merge()
	_test_no_merge_with_two()
	_test_diagonal_does_not_merge()
	_test_two_step_cascade()
	_test_three_step_cascade()
	_test_tier_10_bonus_and_empty_anchor()
	_test_full_board_and_snapshot()
	_test_invalid_placements()
	_test_preview_merge_is_read_only()
	_test_preview_merge_shapes()
	_test_hold_swap()
	_test_spawn_distribution()
	_print_summary()
	return failures.is_empty()


func _test_tier_table() -> void:
	_check(table != null, "tier table resource loads")
	if table == null:
		return
	_check(table.tiers.size() == 10, "tier table has 10 entries")
	_check(table.get_base_score(1) == 10, "tier 1 base score is 10")
	_check(table.get_base_score(3) == 90, "tier 3 base score is 90")
	_check(table.get_base_score(10) == 100000, "tier 10 base score is 100000")
	_check(is_equal_approx(table.tiers[0].spawn_weight, 0.60), "tier 1 spawn weight is 60%")
	_check(is_equal_approx(table.tiers[1].spawn_weight, 0.30), "tier 2 spawn weight is 30%")
	_check(is_equal_approx(table.tiers[2].spawn_weight, 0.10), "tier 3 spawn weight is 10%")


func _test_single_merge() -> void:
	var logic := _new_logic()
	logic.set_tier(Vector2i(1, 2), 1)
	logic.set_tier(Vector2i(3, 2), 1)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(2, 2), 1)
	_check(events.size() == 1, "single merge produces one cascade")
	_check(logic.score == 30, "single merge scores 10 x 3 x 1.0 = 30 (got %d)" % logic.score)
	_check(logic.get_tier(Vector2i(2, 2)) == 2, "single merge leaves tier 2 at anchor")
	_check(logic.get_tier(Vector2i(1, 2)) == 0, "single merge clears left cell")
	_check(logic.get_tier(Vector2i(3, 2)) == 0, "single merge clears right cell")
	_check(logic.total_animals() == 1, "single merge leaves exactly one animal")


func _test_l_shape_merge() -> void:
	var logic := _new_logic()
	logic.set_tier(Vector2i(0, 0), 1)
	logic.set_tier(Vector2i(1, 0), 1)
	logic.set_tier(Vector2i(0, 1), 1)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(1, 1), 1)
	_check(events.size() == 1, "L-shaped group produces one cascade")
	if events.size() == 1:
		_check(events[0]["group_size"] == 4, "L-shaped group finds all 4 cells")
		_check(events[0]["points"] == 40, "4-cell group scores 40")
	_check(logic.score == 40, "L-shaped merge total score is 40")
	_check(logic.get_tier(Vector2i(1, 1)) == 2, "L-shaped merge spawns tier 2 at anchor")
	_check(logic.total_animals() == 1, "L-shaped merge clears every group cell")


func _test_no_merge_with_two() -> void:
	var logic := _new_logic()
	logic.set_tier(Vector2i(1, 2), 1)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(2, 2), 1)
	_check(events.is_empty(), "group of two does not merge")
	_check(logic.score == 0, "group of two scores nothing")
	_check(logic.get_tier(Vector2i(1, 2)) == 1 and logic.get_tier(Vector2i(2, 2)) == 1,
		"group of two remains on the board")


func _test_diagonal_does_not_merge() -> void:
	var logic := _new_logic()
	logic.set_tier(Vector2i(1, 1), 1)
	logic.set_tier(Vector2i(3, 3), 1)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(2, 2), 1)
	_check(events.is_empty(), "diagonal neighbours are not part of a merge group")


func _test_two_step_cascade() -> void:
	var logic := _new_logic()
	logic.set_tier(Vector2i(2, 1), 1)
	logic.set_tier(Vector2i(2, 3), 1)
	logic.set_tier(Vector2i(1, 2), 2)
	logic.set_tier(Vector2i(3, 2), 2)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(2, 2), 1)
	_check(events.size() == 2, "two-step cascade produces two events")
	if events.size() == 2:
		_check(events[0]["combo_multiplier"] == 1.0, "first cascade multiplier is 1.0")
		_check(events[1]["combo_multiplier"] == 1.5, "second cascade multiplier is 1.5")
		_check(events[1]["tier"] == 2, "second cascade merges tier 2")
		_check(events[1]["points"] == 135, "tier 2 x 3 x 1.5 = 135")
	_check(logic.score == 165, "two-step cascade total is 165 (got %d)" % logic.score)
	_check(logic.get_tier(Vector2i(2, 2)) == 3, "two-step cascade ends with tier 3")
	_check(logic.total_animals() == 1, "two-step cascade clears consumed groups")


func _test_three_step_cascade() -> void:
	var logic := _new_logic()
	# Tier 1 group: anchor + one edge cell + a cell connected through it.
	logic.set_tier(Vector2i(2, 1), 1)
	logic.set_tier(Vector2i(1, 1), 1)
	# Tier 2 cascade group: anchor + left + right.
	logic.set_tier(Vector2i(1, 2), 2)
	logic.set_tier(Vector2i(3, 2), 2)
	# Tier 3 cascade group: anchor + down + a cell connected through down.
	logic.set_tier(Vector2i(2, 3), 3)
	logic.set_tier(Vector2i(3, 3), 3)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(2, 2), 1)
	_check(events.size() == 3, "three-step cascade produces three events")
	if events.size() == 3:
		_check(events[2]["combo_multiplier"] == 2.0, "third cascade multiplier is 2.0")
		_check(events[2]["points"] == 540, "tier 3 x 3 x 2.0 = 540")
	_check(logic.score == 705, "three-step cascade total is 705 (got %d)" % logic.score)
	_check(logic.get_tier(Vector2i(2, 2)) == 4, "three-step cascade ends with tier 4")


func _test_tier_10_bonus_and_empty_anchor() -> void:
	var logic := _new_logic()
	logic.set_tier(Vector2i(2, 1), 10)
	logic.set_tier(Vector2i(1, 2), 10)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(2, 2), 10)
	_check(events.size() == 1, "tier 10 merge produces one event")
	if events.size() == 1:
		_check(events[0]["clear_bonus"] == 50000, "tier 10 event contains 50k bonus")
		_check(events[0]["spawned_tier"] == 0, "tier 10 does not spawn a tier 11")
	_check(logic.score == 350000, "tier 10 merge scores 300000 + 50000")
	_check(logic.get_tier(Vector2i(2, 2)) == 0, "tier 10 leaves the anchor empty")


func _test_full_board_and_snapshot() -> void:
	var logic := _new_logic()
	for y: int in GridLogic.BOARD_SIZE:
		for x: int in GridLogic.BOARD_SIZE:
			logic.set_tier(Vector2i(x, y), 1)
	_check(logic.is_full(), "a board with 25 animals reports full")
	_check(logic.get_empty_cells().is_empty(), "a full board has no empty cells")

	logic.set_tier(Vector2i(0, 0), 5)
	var snapshot: Dictionary = logic.snapshot()
	logic.set_tier(Vector2i(0, 0), 9)
	logic.score = 777
	_check(logic.restore(snapshot), "snapshot restores")
	_check(logic.get_tier(Vector2i(0, 0)) == 5, "snapshot restores grid contents")
	_check(logic.score == 0, "snapshot restores score")

	logic.reset()
	_check(logic.total_animals() == 0, "reset clears the board")
	_check(logic.score == 0, "reset clears the score")


func _test_invalid_placements() -> void:
	var logic := _new_logic()
	_check(not logic.place_animal(Vector2i(-1, 0), 1), "cannot place outside the board")
	_check(not logic.place_animal(Vector2i(5, 0), 1), "cannot place past the right border")
	_check(not logic.place_animal(Vector2i(0, 0), 0), "cannot place tier 0")
	_check(not logic.place_animal(Vector2i(0, 0), 11), "cannot place tier 11")
	_check(logic.place_animal(Vector2i(0, 0), 1), "can place a valid animal")
	_check(not logic.place_animal(Vector2i(0, 0), 1), "cannot place on an occupied cell")


func _test_preview_merge_is_read_only() -> void:
	var logic := _new_logic()
	logic.set_tier(Vector2i(1, 2), 1)
	logic.set_tier(Vector2i(3, 2), 1)
	var before: Dictionary = logic.snapshot()
	var preview: Array[Vector2i] = logic.preview_merge(Vector2i(2, 2), 1)
	_check(preview.size() == 3, "preview_merge finds a potential group of 3")
	_check(preview.has(Vector2i(2, 2)), "preview_merge includes the hypothetical cell")
	_check(logic.is_empty(Vector2i(2, 2)), "preview_merge leaves the board untouched")
	_check(logic.score == 0, "preview_merge does not score")
	_check(logic.snapshot() == before, "preview_merge does not modify grid state")
	_check(logic.would_merge(Vector2i(2, 2), 1), "would_merge agrees with preview_merge")


func _test_preview_merge_shapes() -> void:
	var logic := _new_logic()
	logic.set_tier(Vector2i(1, 2), 1)
	var preview_two: Array[Vector2i] = logic.preview_merge(Vector2i(2, 2), 1)
	_check(preview_two.is_empty(), "preview_merge reports no merge for a pair")

	logic.set_tier(Vector2i(0, 0), 2)
	logic.set_tier(Vector2i(1, 0), 2)
	logic.set_tier(Vector2i(0, 1), 2)
	var preview_l: Array[Vector2i] = logic.preview_merge(Vector2i(1, 1), 2)
	_check(preview_l.size() == 4, "preview_merge handles an L-shaped group of 4")
	_check(logic.preview_merge(Vector2i(2, 2), 1).is_empty(),
		"preview_merge does not merge a pair")
	_check(logic.preview_merge(Vector2i(0, 2), 1).is_empty(),
		"preview_merge does not mix tiers")
	_check(logic.preview_merge(Vector2i(1, 2), 0).is_empty(),
		"preview_merge rejects tier 0")
	_check(logic.preview_merge(Vector2i(6, 6), 1).is_empty(),
		"preview_merge rejects cells outside the board")


func _test_hold_swap() -> void:
	var logic := _new_logic()
	var empty_hold: Dictionary = logic.swap_hold(3, 0)
	_check(bool(empty_hold["valid"]), "hold swap is valid for a base pet")
	_check(int(empty_hold["hold_tier"]) == 3, "empty hold stores the current pet")
	_check(int(empty_hold["current_tier"]) == 0, "empty hold asks the queue for a replacement")
	_check(bool(empty_hold["needs_next"]), "empty hold requests a new next pet")

	var exchange: Dictionary = logic.swap_hold(4, 9)
	_check(int(exchange["current_tier"]) == 9, "hold swap brings the stored pet out")
	_check(int(exchange["hold_tier"]) == 4, "hold swap stores the old current pet")
	_check(not bool(exchange["needs_next"]), "swap with a stored pet does not consume the queue")

	var invalid: Dictionary = logic.swap_hold(0, 2)
	_check(not bool(invalid["valid"]), "hold swap rejects an empty current pet")
	_check(int(invalid["hold_tier"]) == 2, "invalid hold swap preserves the stored pet")


func _test_spawn_distribution() -> void:
	if table == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260412
	var counts: Dictionary = {1: 0, 2: 0, 3: 0}
	const ROLLS: int = 20000
	for i: int in ROLLS:
		var tier: int = table.roll_spawn_tier(rng)
		_check_once(tier >= 1 and tier <= 3, "base spawn pool only rolls tiers 1..3")
		counts[tier] = int(counts[tier]) + 1
	var p1: float = float(counts[1]) / float(ROLLS)
	var p2: float = float(counts[2]) / float(ROLLS)
	var p3: float = float(counts[3]) / float(ROLLS)
	_check(absf(p1 - 0.60) < 0.02, "tier 1 frequency ~60%% (got %.2f%%)" % (p1 * 100.0))
	_check(absf(p2 - 0.30) < 0.02, "tier 2 frequency ~30%% (got %.2f%%)" % (p2 * 100.0))
	_check(absf(p3 - 0.10) < 0.02, "tier 3 frequency ~10%% (got %.2f%%)" % (p3 * 100.0))


func _new_logic() -> GridLogic:
	return GridLogic.new(table)


func _check(condition: bool, label: String) -> void:
	checks += 1
	if condition:
		print("  PASS  ", label)
	else:
		failures.append(label)
		print("  FAIL  ", label)


var _once_checks: Dictionary = {}


func _check_once(condition: bool, label: String) -> void:
	if _once_checks.has(label):
		return
	_once_checks[label] = true
	_check(condition, label)


func _print_summary() -> void:
	print("")
	print("================================================")
	print("CubeZoo logic tests: %d checks, %d failure(s)" % [checks, failures.size()])
	if not failures.is_empty():
		for failure: String in failures:
			print("  FAILED: ", failure)
		print("RESULT: FAIL")
	else:
		print("RESULT: PASS")
	print("================================================")
