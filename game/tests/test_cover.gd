extends RefCounted
## The world under the world map: it is not drawn, and it is there again in the same frame in which the map goes, by each way.

const Stage := preload("res://tests/stage.gd")
var t: Object
var _world: World
var _e: Node
var _map: Node
var _menu: Node
var _net: Node
var _own := false                  ## this suite opened the stage: the next one stands at the same place


## What the player sees now: exactly one of the two.
func _sees(what: String, label: String) -> void:
	var map: bool = _map.world_map.is_visible_in_tree()
	t.check(map == (what == "map") and _e._picture.visible == not map and _e.rests() == map and _e.covered == map, "%s: the map %s, the picture %s, it rests %s" % [label, map, _e._picture.visible, _e.rests()])


func _open(label: String) -> void:
	_menu._show_game()
	_map.show_map(true)
	_sees("map", "%s, open" % label)
	await t.process_frame
	await t.process_frame
	_sees("map", "%s, two frames later" % label)


func _start() -> void:
	if _map:
		return
	_own = Stage.world == null
	_world = await Stage.open(t)
	_e = _world.module(&"environment")
	_net = _world.module(&"net")      # the menu needs more of it than the stage has
	_world.modules.erase(&"net")
	for title: StringName in [&"menu", &"map"]:
		var node: Node = load("res://%s/%s.gd" % [title, title]).new()
		_world.modules[title] = node
		_world.add_child(node)
	_menu = _world.module(&"menu")
	_map = _world.module(&"map")
	_menu.open(_world)
	await _map.setup(_world)
	await _menu.setup(_world)
	_menu._running = true
	_world.player.place(Vector3(24, -0.9, -9), PI)


func _end() -> void:
	for title: StringName in [&"menu", &"map"]:
		_world.modules[title].free()
		_world.modules.erase(title)
	_world.modules[&"net"] = _net
	_world.player.active = false
	_map = null
	if _own:
		Stage.close()


func test_each_way_out_of_the_map_brings_the_world_in_the_same_frame() -> bool:
	await _start()
	await _open("the key")
	_map.show_map(false)
	_sees("world", "the key")

	await _open("the pause")      # Esc, and a death: the player is not active
	_menu.pause()
	_map._process(0.016)
	_sees("world", "the pause")
	_map._update()
	_sees("world", "the pause, some frames later")
	_menu.resume()
	_map._process(0.016)
	_sees("map", "after the pause the map is there again")
	_world.player.active = false
	_map._process(0.016)
	_sees("world", "a death")

	await _open("the link broke")
	_menu._running = false
	_menu.show_page("menu")
	_map._process(0.016)
	_sees("world", "the first page")
	t.check(not _map.open, "the map is shut")
	_menu._running = true

	await _open("into a house")
	_world.player.place(Vector3(8.0, 5.65, 4.2), PI)
	_map._update()
	t.check(_map.open and not _map.world_shown, "the plan of the floor")
	_sees("world", "the plan does not cover the window")
	_world.player.place(Vector3(24, -0.9, -9), PI)

	await _open("a page over the game")
	var covered: Array[CanvasLayer] = []
	_page(_world, covered, true)
	_sees("world", "a page hides the layer of the map")
	_page(_world, covered, false)
	_sees("map", "the page is shut")

	for i in 2:      # the minimap draws in each second frame
		_map._process(0.016)
		_map._mini_port.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_map.show_map(false)
		_map._process(0.016)
		t.equal(_map._mini_port.render_target_update_mode, SubViewport.UPDATE_ONCE, "the minimap is new in the first picture")
		_map._process(0.016)
		_map.show_map(true)
		if i == 0:
			_map._turn = not _map._turn

	(t as SceneTree).root.size_changed.emit()
	await t.process_frame
	_sees("map", "another size of the window")
	_map.show_map(false)
	_sees("world", "the end")
	return true


func _page(world: World, covered: Array[CanvasLayer], on: bool) -> void:
	(load("res://menu/stage.gd") as GDScript).cover(world, null, covered, on)


## The driver and the map ask for a pause of the picture at the same time, in each order.
func test_the_map_and_the_shaders_do_not_undo_each_other() -> bool:
	await _start()
	var on := func() -> bool: return not _e.rests() and _e.view.render_target_update_mode == SubViewport.UPDATE_ALWAYS
	Shaders.loading = true
	for order: Array in [["driver", "map"], ["map", "driver"]]:
		for step: bool in [true, false]:
			for who: String in order:
				if who == "driver":
					Shaders.resting = step
					Shaders._tell()
				else:
					_e.cover(step)
				var expected: bool = not Shaders.resting and not _e.covered
				t.equal(on.call(), expected, "%s, %s says %s" % [order, who, step])
	Shaders.loading = false
	# new materials in the game: only a drawn world asks the driver for their programs
	_e.cover(true)
	t.check(_e.rests(), "the map lies over the world")
	var done := [false]
	var settled := func() -> void:
		await Shaders.settle(t)
		done[0] = true
	settled.call()
	t.check(not _e.rests(), "somebody waits for programs: the world is drawn under the map")
	_e.cover(false)
	_e.cover(true)
	t.check(not _e.rests(), "… also after the map went and came")
	for i in 8:
		await t.process_frame
	t.check(done[0] and _e.rests(), "the programs are there: it rests again")
	_e.cover(false)
	t.check(not _e.rests() and _e._picture.visible, "the end")
	return true


func test_nothing_is_old_after_the_map() -> bool:
	await _start()
	var grass: Node = _world.module(&"plants").grass
	_e.cover(true)
	grass._bake(Vector3(300, 0, 300))
	for i in 6:
		await t.process_frame
	t.equal(grass._map.render_target_update_mode, SubViewport.UPDATE_ALWAYS, "the map of the lawn waits for a picture")
	_e._size._frames.assign([1.0, 1.0])
	_e._resolution(0.001)
	t.equal(_e._size._frames.size(), 0, "short frames of the map do not make the picture finer")
	_e.set_env({"hour": 23.0, "rate": 0.0, "weather": "clear"}, true)
	_e._sky_time = -INF
	_e._sky_day = 1.0
	_e.refresh(0.0)
	t.check(_e._sky_late, "the night came under the map")
	_e.cover(false)
	t.check(not _e._sky_late and _e.environment.sky.process_mode == Sky.PROCESS_MODE_QUALITY, "the whole light of the sky comes with the first picture")
	RenderingServer.frame_post_draw.emit()      # without a screen nobody does it
	t.equal(_e.environment.sky.process_mode, Sky.PROCESS_MODE_INCREMENTAL, "… and then in parts as before")
	for i in 4:
		await t.process_frame
	t.equal(grass._map.render_target_update_mode, SubViewport.UPDATE_DISABLED, "the map of the lawn is drawn")
	_end()
	return true
