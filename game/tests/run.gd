extends SceneTree
## All tests: each `test_*` method of each res://tests/test_*.gd. A test returns true at its end.

var passed := 0
var failed := 0


func _initialize() -> void:
	await process_frame
	for file in DirAccess.get_files_at("res://tests"):
		if OS.has_environment("ONLY") and not file.contains(OS.get_environment("ONLY")) or not (file.begins_with("test_") and file.ends_with(".gd")):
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
