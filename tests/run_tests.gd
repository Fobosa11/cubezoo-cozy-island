extends SceneTree
## Headless entry point used by both CI and the README:
##   godot --headless --path . --script res://tests/run_tests.gd


func _init() -> void:
	print("CubeZoo :: headless test runner")
	var suite_script: Script = load("res://tests/test_merge.gd")
	if suite_script == null:
		printerr("Could not load tests/test_merge.gd")
		quit(2)
		return
	var suite: RefCounted = suite_script.new()
	var ok: bool = bool(suite.call("run"))
	quit(0 if ok else 1)
