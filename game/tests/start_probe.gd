extends SceneTree
## A start without a page, as the app does it: the values of the loading bar, one line each, then the end.
## godot --headless --path game --script res://tests/start_probe.gd

func _initialize() -> void:
	await process_frame
	var files: Node = root.get_node("Files")
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while main.get("world") == null or main.world.module(&"menu") == null:
		await process_frame
	var menu: Node = main.world.module(&"menu")
	var from := Time.get_ticks_msec()
	menu.progressed.connect(func(part: float, key: String) -> void: print("bar: %.4f %d %s" % [part, Time.get_ticks_msec() - from, key]))
	await process_frame
	menu._choose({"spectate": true})
	while not files.started:
		await process_frame
	print("bar: end")
	quit()
