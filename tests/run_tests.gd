extends SceneTree
## Headless entry point used by both CI and the README:
##   godot --headless --path . --script res://tests/run_tests.gd

const SUITES: Array[String] = [
	"res://tests/test_merge.gd",
	"res://tests/test_stage6.gd",
	"res://tests/test_stage7.gd",
]


func _init() -> void:
	print("CubeZoo :: headless test runner")
	var all_ok: bool = true
	for path: String in SUITES:
		var suite_script: Script = load(path)
		if suite_script == null:
			printerr("Could not load " + path)
			all_ok = false
			continue
		var suite: RefCounted = suite_script.new()
		var ok: bool = bool(suite.call("run"))
		all_ok = all_ok and ok
	quit(0 if all_ok else 1)
