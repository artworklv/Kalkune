extends RefCounted
## The whole game as the app starts it, without the first page: for the tools that measure it (app_speed.gd, texture_units.gd).


## Ends when the player stands in the world.
static func open(tree: SceneTree) -> World:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	var world: World = main.world
	var menu := world.module(&"menu")
	menu.debug = true                # as the page with ?debug: no first page, no wait for the mouse
	menu.chosen.emit()
	while not menu.get("_running"):
		await tree.process_frame
	var net := world.module(&"net")
	if net.mode == "menu":      # as `Kalkune -- join=<name>`: he plays, alone, with his gun and his HUD
		net.play("Speed", 0, {})
	return world
