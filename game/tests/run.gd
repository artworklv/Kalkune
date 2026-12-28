extends SceneTree
## All tests: each `test_*` method of each res://tests/test_*.gd. A test returns true at its end.
## `… --script res://tests/run.gd -- territory` runs only test_territory.gd.

var passed := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	for file in DirAccess.get_files_at("res://tests"):
		if OS.has_environment("ONLY") and not file.contains(OS.get_environment("ONLY")) or not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var only := OS.get_cmdline_user_args()
		if only and file.trim_prefix("test_").trim_suffix(".gd") not in only:
			continue
		var suite: Object = load("res://tests/" + file).new()
		suite.set("t", self)
		for method: Dictionary in suite.get_method_list():
			var title: String = method.name
			if title.begins_with("test_") and await suite.call(title) != true:
				failed += 1
				push_error("FAIL %s.%s did not finish" % [file, title])
		if suite is Node:
			suite.free()
		# a suite of the vehicles lets the time run faster (driving_ground.gd): not for the next one
		Engine.time_scale = 1.0
		Engine.physics_ticks_per_second = 60
		Engine.max_physics_steps_per_frame = 8
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		push_error("FAIL " + label)


func equal(actual: Variant, expected: Variant, label: String) -> void:
	check(actual == expected, "%s: expected %s, got %s" % [label, expected, actual])
