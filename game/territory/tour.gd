class_name TownTour
extends Node
## Visits every built tile: it loads, and a falling player meets the ground or a water at some points. For the page with `?debug`
## (`kalkune.town(command)`, tools/tour.mjs), for a run without a page with its door for the tests (core/probe.gd; tools/tour.mjs
## --native) and for the tests without a window.

const POINTS: Array[Vector2] = [Vector2(0.5, 0.5), Vector2(0.17, 0.21), Vector2(0.83, 0.19), Vector2(0.21, 0.81), Vector2(0.79, 0.77)]

var rows: Array[Dictionary] = []
var running := false
var may_change := true      ## false on the server of the players: only the state (owner requirement 13)
var _land: Territory
var _world: World
var _call: JavaScriptObject


func _init(land: Territory, world: World) -> void:
	_land = land
	_world = world


## The page: `kalkune.town('{"do": "view", …}')` leaves its answer in `kalkune.answer`. Without a page the door gives the same answer.
func serve() -> void:
	if not OS.has_feature("web"):
		var door := Probe.door(_world)
		if door:
			door.commands["town"] = func(text: String) -> String: return JSON.stringify(_do(JSON.parse_string(text)))
		return
	_call = JavaScriptBridge.create_callback(func(args: Array) -> void:
		JavaScriptBridge.get_interface("kalkune").answer = JSON.stringify(_do(JSON.parse_string(args[0]))))
	JavaScriptBridge.get_interface("kalkune").town = _call


func _do(ask: Dictionary) -> Variant:
	var player := _world.player
	match ask.do if may_change or ask.do == "rows" else "state":
		"go":
			player.place(Vector3(ask.x, ask.get("y", _land.ground(ask.x, ask.z) + 1.0), ask.z), ask.get("yaw", player.yaw))
			player.pitch = ask.get("pitch", 0.0)
		"view":      # a camera without a body, over the ground
			player.set_physics_process(false)
			player.set_process(false)
			var base := _land.ground(ask.x, ask.z)
			player.position = Vector3(ask.x, (0.0 if is_nan(base) else base) + ask.get("up", 1.6) - 1.6, ask.z)
			player.camera.position.y = 1.6
			player.camera.rotation = Vector3(ask.get("pitch", 0.0), ask.get("yaw", 0.0), 0)
		"body":
			player.set_physics_process(true)
		"tour":
			run(ask.get("tiles", []))
		"rows":
			return {"rows": rows, "running": running}
		"drive":
			drive(Vector2(ask.x, ask.z), Vector2(ask.to_x, ask.to_z), ask.speed)
		"use":
			return str(_land.use(player.camera.global_position, player.camera.global_position - player.camera.global_basis.z * 2.4))
		"door":      # in front of the street door of a house
			for d: TownHouses.Door in _land.houses.doors.values():
				if d.house.id == ask.house and d.outside:
					var middle := d.pose() * Vector3(d.size.x / 2.0, 0, 0)
					var out := middle - d.house.box.get_center()
					var way := d.pose().basis.z * signf(d.pose().basis.z.dot(Vector3(out.x, 0, out.z)))
					player.set_physics_process(true)
					player.set_process(true)
					player.place(middle + way * 1.4 + Vector3.UP * 0.4, atan2(way.x, way.z))
					player.pitch = 0.0
		"gate":      # in front of the nearest gate or wicket that stands
			var kind := TownThings.WICKET if ask.get("wicket", false) else TownThings.GATE
			var best := INF
			var leaf: TownThings.Leaf = null
			for l: TownThings.Layer in _land.things.layers.values():
				for n in l.ids.size():
					if int(l.rows[n * 14 + 1]) != kind or _land.things.fell.has(int(l.ids[n])):
						continue
					for x: TownThings.Leaf in _land.things._leaves(l, n):
						var d := x.hinge.distance_to(player.position)
						if d < best:
							best = d
							leaf = x
			if leaf == null:
				return "none"
			var centre := leaf.pose() * leaf.box.get_center()
			var off := leaf.pose().basis.z * 1.5
			player.set_physics_process(true)
			player.set_process(true)
			player.place(Vector3(centre.x + off.x, _land.ground(centre.x + off.x, centre.z + off.z) + 0.3, centre.z + off.z), atan2(off.x, off.z))
			player.pitch = -0.35
			return str([leaf.id, leaf.wicket, _land.things.is_open(leaf), centre])
		"blast":      # where the eye looks
			var from := player.camera.global_position
			var hit := _world.ray(from, from - player.camera.global_basis.z * 60.0, 0xffffffff)
			return str(_land.blast(hit.get("position", from), ask.radius, true, float(ask.get("hole", 0.0))))
		"hour":
			var environment := _world.module(&"environment")
			if environment:
				environment.set_clock(ask.hour, 0.0, ask.get("weather", 0))
			_land.test_hour = ask.hour
	var out := _land.state()
	out.at = [player.position.x, player.position.y, player.position.z]
	var base := _land.ground(player.position.x, player.position.z)
	out.ground = null if is_nan(base) else base
	out.ready = _land.settled()
	out.fps = Performance.get_monitor(Performance.TIME_FPS)
	out.draws = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	out.drawn = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	out.memory = Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6
	out.video = Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6
	return out


## The tiles as a snake, so that the next one is a neighbour; `only` = keys, [] = all.
func run(only: Array) -> void:
	running = true
	rows.clear()
	var list: Array = only.duplicate()
	if list.is_empty():
		for t: Array in _land.meta.tiles.built:
			list.append("%d,%d" % [t[0], t[1]])
		list.sort_custom(func(a: String, b: String) -> bool:
			var p := a.split(",")
			var q := b.split(",")
			return int(p[0]) < int(q[0]) or (p[0] == q[0] and (int(p[1]) < int(q[1])) == (int(p[0]) % 2 == 0)))
	for key: String in list:
		rows.append(await _visit(key))
	running = false


func _visit(key: String) -> Dictionary:
	var ij := key.split(",")
	var rect := TownTile.rect_of(_land.meta.tiles, int(ij[0]), int(ij[1]))
	var player := _world.player
	var began := Time.get_ticks_msec()
	player.place(Vector3(rect.get_center().x, 30, rect.get_center().y), 0.0)
	while not (_land.tiles.has(key) and _land.tiles[key].solid and _land.tiles[key].shown):
		await get_tree().process_frame
		if Time.get_ticks_msec() - began > 60000:
			return {"key": key, "fault": "did not load in 60 s"}
	var tile := _land.tiles[key]
	var out := {"key": key, "ms": Time.get_ticks_msec() - began, "triangles": tile.triangles, "bodies": tile.bodies.size(), "trees": tile.trees.size() / 10, "houses": _land.houses._of_tile[key].size(),
		"things": _land.things.layers[key].ids.size(), "water": tile.has_water(), "simple": tile.simple, "points": 0, "stood": 0, "afloat": 0, "open": 0, "interiors": 0, "ready": 0, "fell": []}
	for house: TownHouses.House in _land.houses._of_tile[key]:      # each interior: it loads, and a player stands in a room
		if house.interiors.is_empty():
			continue
		out.open += 1
		for part in house.interiors:
			out.interiors += 1
			var middle := part.box.get_center()
			player.place(Vector3(middle.x, part.box.position.y + 0.6, middle.z), 0.0)
			var end := Time.get_ticks_msec() + 20000
			while not part.ready and Time.get_ticks_msec() < end:
				await get_tree().process_frame
			out.ready += int(part.ready)
	for p in POINTS:
		var x := rect.position.x + p.x * rect.size.x
		var z := rect.position.y + p.y * rect.size.y
		if _land.in_site(x, z, 1.0):
			continue
		out.points += 1
		var hit := _world.ray(Vector3(x, 120, z), Vector3(x, -120, z), Site.LAYER_WORLD)
		if hit.is_empty():
			out.fell.append([x, z, "no ground"])
			continue
		player.place(hit.position + Vector3.UP * 1.5, 0.0)
		var frames := 0
		while frames < 240:
			await get_tree().physics_frame
			frames += 1
			if frames > 5 and (player.is_on_floor() or player.swims):
				break
		var y := _land.ground(player.position.x, player.position.z)
		if player.swims:
			out.afloat += 1
		elif player.is_on_floor() and (player.position.y > y - 1.0 or _land.water_depth(player.position) > 0.0):
			out.stood += 1
		else:
			out.fell.append([x, z, "at %.2f, ground %.2f" % [player.position.y, y]])
	return out


## A flight over the ground at a steady speed: the times of the frames go to `rows`.
func drive(from: Vector2, to: Vector2, speed: float) -> void:
	running = true
	rows.clear()
	var player := _world.player
	player.set_physics_process(false)
	var length := from.distance_to(to)
	var way := (to - from) / length
	var s := 0.0
	var last := Time.get_ticks_usec()
	var times := PackedFloat32Array()
	var work := PackedFloat32Array()
	var missing := 0
	player.camera.rotation = Vector3(-0.05, atan2(-way.x, -way.y), 0)
	while s < length:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var delta := (now - last) / 1e6
		last = now
		times.append(delta * 1000.0)
		work.append(_land.longest / 1000.0)
		_land.longest = 0
		s += speed * minf(delta, 0.1)
		var p := from + way * s
		var y := _land.ground(p.x, p.y)
		if is_nan(y):
			missing += 1
			y = player.position.y
		player.position = Vector3(p.x, lerpf(player.position.y, y, 0.2), p.y)
		_land.velocity = Vector3(way.x, 0, way.y) * speed
	times.sort()
	work.sort()
	var n := times.size()
	rows.append({"frames": n, "median": times[n / 2], "p99": times[int(n * 0.99)], "longest": times[n - 1], "work_median": work[n / 2], "work_p99": work[int(n * 0.99)], "work_longest": work[n - 1], "missing": missing})
	running = false
