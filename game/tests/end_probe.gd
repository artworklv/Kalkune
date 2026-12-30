extends SceneTree
## The buttons that end a game without a page, in a tree of their own: this process must end by the button, with the code 0.
## godot --headless --path game --script res://tests/end_probe.gd -- menu | stop | file

const FRAMES := 20


func _initialize() -> void:
	await process_frame
	var files: Node = root.get_node("Files")
	var button: Button
	match OS.get_cmdline_user_args()[0]:
		"menu":
			var menu: Node = load("res://menu/menu.gd").new()
			root.add_child(menu)
			menu.show_page("menu")
			button = menu._start.button("quit")
		"stop":
			files.stop("k16_meta.json")
			button = files.sign.button
		"file":      # a file of the start that is not there
			await files.fetch("models/not_there.json")
			button = files.sign.button
	print("text: %s" % (files.sign.words.text if files.sign else button.text))
	print("button: %s" % [button.is_visible_in_tree()])
	button.pressed.emit()
	for i in FRAMES:
		await process_frame
	print("the tree did not end")
	quit(3)
