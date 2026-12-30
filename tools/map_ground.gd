extends SceneTree
## The ground of the map without a page (game/map/ground.gd), in a window with a real graphics card, for tools/map_ground.mjs:
##   godot --path game --script ../tools/map_ground.gd -- tiles <dir>     <dir>/tiles.json ([[L, i, k, ratio], …]) ->
##                                                                         <dir>/init.json (the question `init`) and app_<L>_<i>_<k>_<ratio>.rgba
##   … -- play <out.json> [ground|bare] [<dir>]   the site with the map: it opens, moves and zooms, the minimap in a fast car; the
##                             times of the frames. `bare` = without the ground (as before #277): what the machine and the site
##                             alone do to the frames. <dir> = it gets pictures of the window.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	await process_frame
	if args.size() == 2 and args[0] == "tiles":
		await _tiles(args[1])
	elif args.size() >= 2 and args[0] == "play":
		await _play(args[1], args.size() > 2 and args[2] == "bare", args[3] if args.size() > 3 else "")
	else:
		push_error("use: … -- tiles <dir> | play <out.json>")
	quit()


## The classes of the game by their files: this script is read before the autoloads that they use.
static func _class(path: String) -> GDScript:
	return load("res://%s.gd" % path)


static func _places() -> Object:
	var read := func(name: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/%s" % name))
	return _class("map/places").new(read.call("k16_meta.json"), read.call("kvartal.json"), read.call("town_meta.json"))


func _tiles(dir: String) -> void:
	var map: Control = _class("map/world_map").new()
	var question: Dictionary = map.take(_places())
	map.free()
	FileAccess.open(dir.path_join("init.json"), FileAccess.WRITE).store_string(JSON.stringify(question))
	var ground: Node = _class("map/ground").new()
	root.add_child(ground)
	if (await ground.names(question)).is_empty():
		push_error("no names")
		return
	var times: Array[float] = []
	# what a frame of the drawing costs: the time of the engine and of the graphics card for its viewport, and the whole frame
	var drawing: RID = ground._drawing.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(drawing, true)
	var most := [0.0, 0.0, 0.0, Time.get_ticks_usec()]
	var watch := func() -> void:
		var now := Time.get_ticks_usec()
		most[0] = maxf(most[0], RenderingServer.viewport_get_measured_render_time_cpu(drawing))
		most[1] = maxf(most[1], RenderingServer.viewport_get_measured_render_time_gpu(drawing))
		most[2] = maxf(most[2], (now - most[3]) / 1000.0)
		most[3] = now
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var first := true
	process_frame.connect(watch)
	most[3] = Time.get_ticks_usec()
	for t: Array in JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("tiles.json"))):
		var from := Time.get_ticks_usec()
		var page: SubViewport = await ground.tile({"op": "tile", "L": t[0], "i": t[1], "k": t[2], "n": 512, "ratio": t[3]})
		if page == null:
			push_error("no tile %s" % [t])
			return
		times.append((Time.get_ticks_usec() - from) / 1000.0)
		if first:      # the first tile brings the pictures of the whole territory
			first = false
			print("the first tile with the pictures of the territory: %.0f ms, its longest frame %.1f ms" % [times[0], most[2]])
			most[2] = 0.0
		var image := page.get_texture().get_image()
		most[3] = Time.get_ticks_usec()      # the way of the pixels to this file is not a part of the game
		image.convert(Image.FORMAT_RGBA8)
		FileAccess.open(dir.path_join("app_%d_%d_%d_%d.rgba" % t), FileAccess.WRITE).store_buffer(image.get_data())
		page.free()
	times.sort()
	process_frame.disconnect(watch)
	print("tiles: %d, ms for one: median %.1f, most %.1f. Longest frame after the first tile: %.1f ms; the drawing in a frame at most: engine %.2f ms, graphics card %.2f ms" % [times.size(), times[times.size() / 2], times[-1], most[2], most[0], most[1]])
	ground.free()


## The longest frames of `seconds`, while `each` runs in each frame with the time from 0 to 1.
func _frames(seconds: float, each: Callable) -> Dictionary:
	var times: Array[float] = []
	var from := Time.get_ticks_usec()
	var last := from
	while last - from < seconds * 1e6:
		each.call((last - from) / (seconds * 1e6))
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	return {"frames": times.size(), "median_ms": snappedf(times[times.size() / 2], 0.01), "p99_ms": snappedf(times[times.size() * 99 / 100], 0.01), "longest_ms": snappedf(times[-1], 0.01)}


func _shot(dir: String, name: String) -> void:
	if dir:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir.path_join(name + ".png"))


func _play(out: String, without: bool, shots: String) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)      # the time of a frame is its work
	var world: Node = await _class("tests/stage").open(self)
	var map: Node = _class("map/map").new()
	world.modules[&"map"] = map
	world.add_child(map)
	await map.setup(world)
	var view: Control = map.world_map
	while not view.ready_to_draw:
		await process_frame
	view.failed = without      # then it asks for no tile
	while without and not view._asked.is_empty():
		await process_frame
	if without:
		view._tiles.clear()
	world.player.position = Vector3(8, 0.2, -14)
	world.player.active = true
	var result := {"bare": without, "window": [root.size.x, root.size.y], "card": RenderingServer.get_video_adapter_name(), "ratio": view._ratio}
	# the tiles of the whole territory are there before the first picture of the game
	var from := Time.get_ticks_msec()
	while not without and view._tiles.size() < view._whole().size() and Time.get_ticks_msec() - from < 60000:
		await process_frame
	result.whole_ms = Time.get_ticks_msec() - from
	result.yard = await _frames(3.0, func(_t: float) -> void: pass)
	# the map opens at the player: no tile of this place is there yet
	map.show_map(true)
	result.opens = await _frames(3.0, func(_t: float) -> void: pass)
	await _shot(shots, "map")
	# … and a second time: what the first opening makes only once (panels, programs of the graphics card) is there
	map.show_map(false)
	await _frames(0.5, func(_t: float) -> void: pass)
	map.show_map(true)
	result.opens_again = await _frames(3.0, func(_t: float) -> void: pass)
	# the wheel: to the nearest view and back, the cursor not on the player
	view.move(Vector2(260, -140))
	result.zooms = await _frames(8.0, func(t: float) -> void: view.zoom(1.035 if t < 0.5 else 1.0 / 1.035))
	view.zoom(0.02)
	result.whole = await _frames(2.0, func(_t: float) -> void: pass)
	await _shot(shots, "map_whole")
	# a drag over the map, 900 px in a second
	view.zoom(150.0)
	await _frames(1.5, func(_t: float) -> void: pass)
	await _shot(shots, "map_near")
	view.press()
	var was := [Time.get_ticks_usec()]
	result.moves = await _frames(8.0, func(t: float) -> void:
		var now := Time.get_ticks_usec()
		view.move(Vector2(900.0 if t < 0.5 else -900.0, 500.0 if t < 0.5 else -500.0) * (now - was[0]) / 1e6)
		was[0] = now)
	view.release()
	result.tiles_after = view._tiles.size()
	map.show_map(false)
	await process_frame
	# The minimap in a car: 40 m in a second (144 km/h) along the street, then 4 times as fast. A frame is bare when a square
	# of the minimap has no tile of its own level yet (a larger one stands in), and empty when it has no ground at all.
	# Without a limit of the frames a frame is its work; with 60 frames in a second a tile needs the time that it needs in the game.
	for speed: float in [40.0, 160.0]:
		for limit: int in [0, 60]:
			Engine.max_fps = limit
			var bare := [0, 0]      # bare frames, empty ones
			var start := Vector3(-1500, 0.2, 400 + limit)
			var took := await _frames(8.0, func(t: float) -> void:
				world.player.position = start + Vector3(speed * 8.0 * t, 0, -speed * 2.4 * t)
				var shown: Dictionary = view._drawn.get(map._mini_ground, {})
				var levels := {}
				for key: Vector3i in shown:
					levels[key.x] = true
				bare[0] += int(levels.size() > 1)
				bare[1] += int(shown.is_empty()))
			took.bare_frames = bare[0]
			took.empty_frames = bare[1]
			result["car_%d%s" % [speed, "_60" if limit else ""]] = took
		await _shot(shots, "car_%d" % speed)
	Engine.max_fps = 0
	FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify(result, "  "))
	print(JSON.stringify(result))
