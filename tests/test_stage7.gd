extends RefCounted
## Stage 7 tests: wind shift, cell modifiers, boost charge and save fields.

const SAVE_TEST_PATH: String = "user://stage7_test_save.json"

var checks: int = 0
var failures: Array[String] = []


func run() -> bool:
	_test_shift_directions()
	_test_shift_single_animal()
	_test_shift_blocked_and_charge()
	_test_ice_blocks_shift()
	_test_shift_resolves_merges()
	_test_bonus_doubles_and_charges()
	_test_ice_melts_after_adjacent_merge()
	_test_bonus_spawn_cap()
	_test_ice_seed()
	_test_save_roundtrip()
	_print_summary()
	return failures.is_empty()


func _test_shift_directions() -> void:
	for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var logic := _logic(5)
		logic.boost_charge = 100
		logic.set_tier(Vector2i(2, 2), 3)
		var result: Dictionary = logic.shift_grid(direction)
		_check(int(result["moved_count"]) == 1, "shift %s moves one animal" % direction)
		_check(logic.get_tier(Vector2i(2, 2) + direction) == 3,
			"shift %s puts the animal on the target cell" % direction)
		_check(logic.is_empty(Vector2i(2, 2)), "shift %s clears the source" % direction)
		_check(logic.boost_charge == 0, "shift %s consumes 100 charge" % direction)


func _test_shift_single_animal() -> void:
	var logic := _logic(5)
	logic.boost_charge = 100
	logic.set_tier(Vector2i(2, 2), 3)
	logic.set_tier(Vector2i(0, 0), 1)
	var result: Dictionary = logic.shift_animal(Vector2i(2, 2), Vector2i.RIGHT)
	_check(int(result["moved_count"]) == 1, "single wind moves the chosen animal")
	_check(logic.get_tier(Vector2i(3, 2)) == 3, "chosen animal reaches the target")
	_check(logic.get_tier(Vector2i(0, 0)) == 1, "other animals are not blown away")
	_check(logic.boost_charge == 0, "single wind spends 100 charge")

	var frozen := _logic(5)
	frozen.boost_charge = 100
	frozen.set_tier(Vector2i(2, 2), 4)
	frozen.set_modifier(Vector2i(2, 2), GridLogic.CellModifier.ICE)
	var frozen_result: Dictionary = frozen.shift_animal(Vector2i(2, 2), Vector2i.LEFT)
	_check(int(frozen_result["moved_count"]) == 0, "selected ICE animal cannot be blown")

	var merge_logic := _logic(5)
	merge_logic.boost_charge = 100
	merge_logic.set_tier(Vector2i(0, 0), 1)
	merge_logic.set_tier(Vector2i(1, 0), 1)
	merge_logic.set_tier(Vector2i(3, 0), 1)
	var merge_result: Dictionary = merge_logic.shift_animal(Vector2i(3, 0), Vector2i.LEFT)
	_check(int(merge_result["moved_count"]) == 1, "single wind moves into a gap")
	_check((merge_result["events"] as Array).size() == 1, "single wind resolves its merge")
	_check(merge_logic.score == 30, "single wind merge scores")
	_check(merge_logic.boost_charge == 15, "single wind recharges on the merge")


func _test_shift_blocked_and_charge() -> void:
	var logic := _logic(5)
	logic.set_tier(Vector2i(0, 0), 1)
	logic.boost_charge = 100
	var result: Dictionary = logic.shift_grid(Vector2i.LEFT)
	_check(int(result["moved_count"]) == 0, "blocked edge shift does not move")
	_check(logic.boost_charge == 100, "blocked shift keeps the charge")
	_check(String(result["reason"]) == "blocked", "blocked shift reports a reason")

	logic.boost_charge = 50
	var no_charge: Dictionary = logic.shift_grid(Vector2i.RIGHT)
	_check(int(no_charge["moved_count"]) == 0, "shift with low charge is rejected")
	_check(String(no_charge["reason"]) == "no_charge", "low charge is reported")


func _test_ice_blocks_shift() -> void:
	var logic := _logic(5)
	logic.boost_charge = 100
	logic.set_tier(Vector2i(2, 2), 4)
	logic.set_modifier(Vector2i(2, 2), GridLogic.CellModifier.ICE)
	var result: Dictionary = logic.shift_grid(Vector2i.RIGHT)
	_check(int(result["moved_count"]) == 0, "ICE animal does not move")
	_check(logic.get_tier(Vector2i(2, 2)) == 4, "ICE animal stays in place")
	_check(logic.boost_charge == 100, "ICE-blocked shift spends no charge")


func _test_shift_resolves_merges() -> void:
	var logic := _logic(5)
	logic.boost_charge = 100
	logic.set_tier(Vector2i(0, 0), 1)
	logic.set_tier(Vector2i(2, 0), 1)
	logic.set_tier(Vector2i(3, 0), 1)
	var result: Dictionary = logic.shift_grid(Vector2i.LEFT)
	_check(int(result["moved_count"]) == 2, "wind moves two animals into the gap")
	_check((result["events"] as Array).size() == 1, "wind triggers a merge after moving")
	_check(logic.get_tier(Vector2i(1, 0)) == 2, "wind merge leaves the spawned tier at the anchor")
	_check(logic.score == 30, "wind merge scores normally")
	_check(logic.boost_charge == 15, "wind spends then recharges on its merge")


func _test_bonus_doubles_and_charges() -> void:
	var logic := _logic(5)
	logic.boost_charge = 0
	logic.set_tier(Vector2i(1, 2), 1)
	logic.set_tier(Vector2i(3, 2), 1)
	logic.set_modifier(Vector2i(1, 2), GridLogic.CellModifier.BONUS)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(2, 2), 1)
	_check(events.size() == 1, "bonus merge still produces one event")
	if events.size() == 1:
		_check(bool(events[0]["bonus_hit"]), "bonus event is marked")
		_check(int(events[0]["points"]) == 60, "bonus merge doubles points")
		_check(int(events[0]["boost_gain"]) == 65, "bonus merge grants 15 + 50 charge")
	_check(logic.boost_charge == 65, "boost charge reaches 65%")
	_check(logic.get_modifier(Vector2i(1, 2)) == GridLogic.CellModifier.NONE,
		"bonus modifier is consumed")


func _test_ice_melts_after_adjacent_merge() -> void:
	var logic := _logic(5)
	logic.set_modifier(Vector2i(0, 0), GridLogic.CellModifier.ICE)
	logic.set_tier(Vector2i(1, 0), 1)
	logic.set_tier(Vector2i(2, 1), 1)
	var events: Array[Dictionary] = logic.place_and_resolve(Vector2i(1, 1), 1)
	_check(events.size() == 1, "merge next to ice resolves")
	_check(logic.get_modifier(Vector2i(0, 0)) == GridLogic.CellModifier.NONE,
		"ice melts after an adjacent merge")
	if events.size() == 1:
		_check((events[0]["melted_cells"] as Array).has(Vector2i(0, 0)),
			"melted cell is reported in the event")


func _test_bonus_spawn_cap() -> void:
	var logic := _logic(5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var attempts: int = 0
	while logic.count_modifier(GridLogic.CellModifier.BONUS) < 2 and attempts < 2000:
		logic.try_spawn_bonus(rng)
		attempts += 1
	_check(attempts < 2000, "bonus cells eventually spawn")
	_check(logic.count_modifier(GridLogic.CellModifier.BONUS) == 2, "at most two bonus cells exist")
	for i: int in 100:
		logic.try_spawn_bonus(rng)
	_check(logic.count_modifier(GridLogic.CellModifier.BONUS) == 2,
		"bonus cap is enforced")


func _test_ice_seed() -> void:
	var logic := _logic(6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var cells: Array[Vector2i] = logic.seed_ice(rng, 3)
	_check(cells.size() == 3, "winter seeding places three ice cells")
	_check(logic.count_modifier(GridLogic.CellModifier.ICE) == 3, "ice count matches")
	for cell: Vector2i in cells:
		_check(logic.get_modifier(cell) == GridLogic.CellModifier.ICE, "seeded cell has ICE")


func _test_save_roundtrip() -> void:
	var manager = load("res://scripts/save_manager.gd").new()
	var logic := _logic(5)
	logic.set_tier(Vector2i(0, 0), 2)
	logic.set_modifier(Vector2i(0, 0), GridLogic.CellModifier.BONUS)
	logic.set_modifier(Vector2i(4, 4), GridLogic.CellModifier.ICE)
	logic.boost_charge = 42
	logic.turn_count = 7
	var undo: Dictionary = manager.make_snapshot(logic.to_cells_array(), 5, 10, 20, 1, 2, 0, true,
		logic.to_modifiers_array(), 35, 6)
	var data: Dictionary = {
		"version": 1,
		"current_level": 2,
		"level_score": 10,
		"total_score": 20,
		"grid_size": 5,
		"grid_cells": logic.to_cells_array(),
		"cell_modifiers": logic.to_modifiers_array(),
		"boost_charge": logic.boost_charge,
		"turn_count": logic.turn_count,
		"current_tier": 1,
		"next_tier": 2,
		"hold_tier": 0,
		"can_hold": true,
		"undo_snapshot": undo,
	}
	_check(manager.validate(data), "stage 7 save passes validation")
	_check(manager.save_game(data, SAVE_TEST_PATH), "stage 7 save writes JSON")
	var loaded: Dictionary = manager.load_game(SAVE_TEST_PATH)
	_check(int(loaded.get("boost_charge", 0)) == 42, "boost charge survives JSON")
	_check(int(loaded.get("turn_count", 0)) == 7, "turn count survives JSON")
	var mods: Array = loaded.get("cell_modifiers", []) as Array
	_check(mods.size() == 5, "cell modifiers matrix survives JSON")
	_check(int((mods[0] as Array)[0]) == 1, "bonus modifier survives JSON")
	_check(int((mods[4] as Array)[4]) == 2, "ice modifier survives JSON")
	_check(int((loaded.get("undo_snapshot", {}) as Dictionary).get("boost_charge", 0)) == 35,
		"undo snapshot stores boost charge")
	manager.clear_save(SAVE_TEST_PATH)
	manager.free()


func _logic(size: int) -> GridLogic:
	return GridLogic.new(null, size)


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
	print("CubeZoo stage 7 tests: %d checks, %d failure(s)" % [checks, failures.size()])
	if not failures.is_empty():
		for failure: String in failures:
			print("  FAILED: ", failure)
		print("RESULT: FAIL")
	else:
		print("RESULT: PASS")
	print("================================================")
