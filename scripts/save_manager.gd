extends Node
## Autoload singleton for the stage-6 save file.
##
## Schema v1:
##   version, current_level, level_score, total_score, grid_size, grid_cells,
##   current_tier, next_tier, hold_tier, can_hold, undo_snapshot
##
## JSON is friendly to external tools and survives engine upgrades. All methods
## accept an optional path so the headless tests never touch the real slot.

const SAVE_VERSION: int = 1
const SAVE_PATH: String = "user://savegame.json"


func default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"current_level": 1,
		"level_score": 0,
		"total_score": 0,
		"grid_size": 5,
		"grid_cells": _empty_cells(5),
		"cell_modifiers": _empty_cells(5),
		"boost_charge": 0,
		"turn_count": 0,
		"current_tier": 1,
		"next_tier": 1,
		"hold_tier": 0,
		"can_hold": true,
		"undo_snapshot": {},
	}


func has_save(path: String = SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


func load_game(path: String = SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return {}
	var data: Dictionary = parsed as Dictionary
	if not validate(data):
		return {}
	return data


func save_game(data: Dictionary, path: String = SAVE_PATH) -> bool:
	if not validate(data):
		push_warning("SaveManager refused to write an invalid save.")
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager could not open %s" % path)
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func clear_save(path: String = SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK


func validate(data: Dictionary) -> bool:
	if int(data.get("version", 0)) != SAVE_VERSION:
		return false
	var level: int = int(data.get("current_level", 0))
	if level < 1 or level > 8:
		return false
	var grid_size: int = int(data.get("grid_size", 0))
	if grid_size < 5 or grid_size > 8:
		return false
	var cells: Variant = data.get("grid_cells")
	if not cells is Array:
		return false
	if not _valid_cells(cells as Array, grid_size):
		return false
	if data.has("cell_modifiers"):
		var modifiers: Variant = data.get("cell_modifiers")
		if not modifiers is Array or not _valid_modifiers(modifiers as Array, grid_size):
			return false
	if data.has("boost_charge"):
		var charge: int = int(data["boost_charge"])
		if charge < 0 or charge > 100:
			return false
	if data.has("turn_count") and int(data["turn_count"]) < 0:
		return false
	for field: String in ["level_score", "total_score", "current_tier", "next_tier", "hold_tier", "can_hold"]:
		if not data.has(field):
			return false
	if int(data["current_tier"]) < 1 or int(data["current_tier"]) > 10:
		return false
	if int(data["next_tier"]) < 1 or int(data["next_tier"]) > 10:
		return false
	if int(data["hold_tier"]) < 0 or int(data["hold_tier"]) > 10:
		return false
	var undo: Variant = data.get("undo_snapshot", {})
	if not undo is Dictionary:
		return false
	return true


func make_snapshot(grid_cells: Array, grid_size: int, level_score: int,
		total_score: int, current_tier: int, next_tier: int, hold_tier: int,
		can_hold: bool, cell_modifiers: Array = [], boost_charge: int = 0,
		turn_count: int = 0) -> Dictionary:
	return {
		"grid_size": grid_size,
		"grid_cells": grid_cells,
		"cell_modifiers": cell_modifiers,
		"boost_charge": clampi(boost_charge, 0, 100),
		"turn_count": turn_count,
		"level_score": level_score,
		"total_score": total_score,
		"current_tier": current_tier,
		"next_tier": next_tier,
		"hold_tier": hold_tier,
		"can_hold": can_hold,
	}


func _valid_cells(cells: Array, grid_size: int) -> bool:
	if cells.size() != grid_size:
		return false
	for row_value: Variant in cells:
		if not row_value is Array:
			return false
		var row: Array = row_value as Array
		if row.size() != grid_size:
			return false
		for tier_value: Variant in row:
			var tier: int = int(tier_value)
			if tier < 0 or tier > 10:
				return false
	return true


func _valid_modifiers(rows: Array, grid_size: int) -> bool:
	if rows.size() != grid_size:
		return false
	for row_value: Variant in rows:
		if not row_value is Array:
			return false
		var row: Array = row_value as Array
		if row.size() != grid_size:
			return false
		for value: Variant in row:
			var modifier: int = int(value)
			if modifier < 0 or modifier > 2:
				return false
	return true


func _empty_cells(grid_size: int) -> Array:
	var cells: Array = []
	for y: int in grid_size:
		var row: Array = []
		for x: int in grid_size:
			row.append(0)
		cells.append(row)
	return cells
