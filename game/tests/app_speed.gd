extends SceneTree
## The frame times of the game without a page, at the places of tools/places.mjs (tools/app_speed.mjs starts it and reads the answer).
## `godot --path game --disable-vsync --script res://tests/app_speed.gd -- <job.json> <answer.json>`, with a window.
## The job: {places: {name: [hour, [x, y, z], yaw, pitch, lamp]}, variants: [{name, graphics, occlusion}], runs, frames, shots, walk}.
## Each place is measured with each variant in turn, so that all variants meet the same load of the machine.

const LONG := 33.0               ## ms: a longer frame goes into the answer with its time and its place
const FAR := 500.0               ## m from the site: the tiles of the territory load first

var _job: Dictionary
var _graphics: Dictionary        ## the options of the page Graphics as the game starts with them
var _world: World
var _last := 0                   ## us
var _times := PackedFloat32Array()
var _collect := false
var _what := "load"
var _long: Array[Array] = []     ## [s since the start, ms, what ran]
var _longest: Dictionary[String, float] = {}


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	_job = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	process_frame.connect(_tick)
	_world = await load("res://tests/app.gd").open(self)
	var answer := {"ready_s": Time.get_ticks_msec() / 1000.0, "card": RenderingServer.get_video_adapter_name(), "api": RenderingServer.get_video_adapter_api_version(),
		"method": RenderingServer.get_current_rendering_method(), "display": DisplayServer.get_name(), "window": [root.size.x, root.size.y], "rows": {}}
	print("speed: ready after %.1f s, %s, %s, window %s" % [answer.ready_s, answer.card, answer.method, root.size])
	var environment: Node = _world.module(&"environment")
	var view: RID = environment.view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	answer.picture = [environment.view.size.x, environment.view.size.y]
	_graphics = environment.graphics.duplicate()
	_what = "settle"
	await _wait(float(_job.get("settle", 18.0)))      # the zombies and the BTR load after the start (tools/speed.mjs)
	if _job.has("walk"):
		await _walk(float(_job.walk))
	var variants: Array = _job.get("variants", [{"name": "app"}])
	for run in int(_job.get("runs", 1)):
		for place: String in _job.places:
			var how: Array = _job.places[place]
			await _go(how)
			for v: Dictionary in variants:
				_what = "%s, %s" % [place, v.name]
				_apply(environment, v)
				await _wait(float(_job.get("rest", 1.5)))
				var t := await _frames(int(_job.get("frames", 250)))
				var row := {"median": t[t.size() / 2], "p95": t[t.size() * 95 / 100], "cpu": RenderingServer.viewport_get_measured_render_time_cpu(view),
					"gpu": RenderingServer.viewport_get_measured_render_time_gpu(view), "calls": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					"triangles": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), "objects": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)}
				(answer.rows.get_or_add(place, {}).get_or_add(v.name, []) as Array).append(row)
				print("speed: %s: %.2f / %.2f ms, card %.2f ms, %d calls, %d triangles" % [_what, row.median, row.p95, row.gpu, row.calls, row.triangles])
				if _job.has("shots") and run == 0:
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("%s/%s-%s.png" % [_job.shots, place.replace(" ", "-"), str(v.name).replace(" ", "-")])
			_apply(environment, {})
	# a card without a packed format of the textures holds them unpacked: the log says "not supported by hardware", and this number is many times larger
	answer.texture_mb = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
	answer.video_mb = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	answer.long = _long
	answer.longest = _longest
	var out := FileAccess.open(args[1], FileAccess.WRITE)
	out.store_string(JSON.stringify(answer))
	out.close()
	quit()


func _tick() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	if _last:
		if _collect:
			_times.append(ms)
		if ms > LONG:
			_long.append([now / 1e6, ms, _what])
		var key := _what.get_slice(",", 0)
		_longest[key] = maxf(_longest.get(key, 0.0), ms)
	_last = now


func _wait(s: float) -> void:
	await create_timer(s).timeout


## The times of `n` frames in ms, sorted.
func _frames(n: int) -> PackedFloat32Array:
	_times.clear()
	_collect = true
	while _times.size() < n:
		await process_frame
	_collect = false
	var out := _times.duplicate()
	out.sort()
	return out


## As `go` of tools/places.mjs.
func _go(how: Array) -> void:
	var at := Vector3(how[1][0], how[1][1], how[1][2])
	var far := at.length() > FAR
	_world.module(&"environment").set_env({"hour": float(how[0]), "rate": 0.0, "weather": "clear"}, true, false)
	for again in 2 if far else 1:
		_world.player.place(at, how[2])
		_world.player.pitch = how[3]
		if how.size() > 4 and not _world.module(&"lamps").units[int(how[4])].on:
			_world.module(&"lamps").use_switch(int(how[4]))
		await _wait(12.0 if far and again == 0 else 3.5 if again == 0 else 1.5)


## The options of one variant; what it does not name is as the game has it.
func _apply(environment: Node, v: Dictionary) -> void:
	var graphics := _graphics.duplicate()
	graphics.merge(v.get("graphics", {}), true)
	if graphics != environment.graphics:
		environment.set_graphics(graphics)
	var walls := _world.get_node_or_null(^"Occluders")      # core/occluders.gd
	if walls:
		walls.set(&"enabled", v.get("occlusion", true))


## The first minutes of a player: `s` seconds through all places, 6 s at each, with a turn. Only the long frames count.
func _walk(s: float) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	var turn := 0
	while Time.get_ticks_msec() < end:
		for place: String in _job.places:
			if Time.get_ticks_msec() >= end:
				break
			var how: Array = _job.places[place]
			_what = "walk %s" % place
			_world.module(&"environment").set_env({"hour": float(how[0]), "rate": 0.0, "weather": "clear"}, true, false)
			_world.player.place(Vector3(how[1][0], how[1][1], how[1][2]), float(how[2]) + turn * PI / 2.0)
			_world.player.pitch = how[3]
			await _wait(1.0)             # the jump itself is no frame of a walk
			_what = "walk"
			for step in 50:
				_world.player.yaw += TAU / 50.0
				await _wait(0.1)
		turn += 1
