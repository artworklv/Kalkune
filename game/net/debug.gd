extends Node
## `?debug` in the address of the page: `kalkune.debug(command)` for the checks in a browser, as `k16.test` of the old game.
## The command and the answer are JSON: {"place": [x, y, z, yaw, pitch]} puts the own player there, {"weapon": w} gives him
## a gun, {"shoot": w} fires it once at what he looks at (with `players` alone, without the module `weapons`), {"send": ev} sends an
## event, {"call": [module, function, arguments]} calls a function of a module; the answer is always the state of the game, with `stats()`
## of the modules that have it, {"run": code} runs a GDScript expression with the `world` as its base (`value` of the answer); the answer is always the state of the game. Only a server on this computer takes the commands: no cheats (owner
## requirement 13). A run without a page takes the same commands through its door for the tests (core/probe.gd).

var world: World
var may_change := false
var _call: JavaScriptObject
var _shots := 0


func _ready() -> void:
	if not OS.has_feature("web"):
		var door := Probe.door(world)
		if door:
			door.commands["debug"] = func(text: String) -> String: return JSON.stringify(run(JSON.parse_string(text)), "", false)
		return
	_call = JavaScriptBridge.create_callback(func(args: Array) -> void:
		JavaScriptBridge.get_interface("kalkune").answer = JSON.stringify(run(JSON.parse_string(str(args[0]))), "", false))
	JavaScriptBridge.get_interface("kalkune").debug = _call


func run(command: Dictionary) -> Dictionary:
	var player := world.player
	var net := world.module(&"net")
	var players := world.module(&"players")
	if not may_change:
		command = {}
	if command.has("place"):
		var p: Array = command.place
		player.place(Vector3(p[0], p[1], p[2]), p[3])
		player.pitch = p[4] if p.size() > 4 else 0.0
		player.reset_physics_interpolation()
	if command.has("weapon"):
		net.weapon = int(command.weapon)
	if command.has("shoot"):
		_shoot(int(command.shoot))
	if command.has("send"):
		net.send(_whole(command.send))
	if command.has("call"):
		world.module(command.call[0]).callv(command.call[1], command.call[2])
	var value: Variant = null
	if command.has("run"):
		var e := Expression.new()
		var names := ["world", "Marshalls", "RenderingServer", "Performance"]
		value = e.get_error_text() if e.parse(command.run, names) != OK else str(e.execute([world, Marshalls, RenderingServer, Performance], world))
	var others := []
	var known: Dictionary = players.list if players else {}      # null while the game loads
	for id: int in known:
		var o: RemotePlayer = known[id]
		others.append({"id": id, "name": o.name, "at": _list(o.position), "yaw": o.yaw, "alive": o.alive, "crouched": o.crouched, "prone": o.prone, "swims": o.swims, "peek": o.peek,
			"weapon": o.weapon, "clip": str(o.actor._base.clip) if o.actor and o.actor._base else "", "shown": o.actor != null and o.actor.visible})
	var stats := {}
	for title in world.modules:
		if world.modules[title].has_method("stats"):
			stats[title] = world.modules[title].stats()
	return {
		"stats": stats,
		"value": value, "mode": net.mode, "id": net.my_id, "alive": net.alive, "ping": net.ping, "at": _list(player.position), "yaw": player.yaw, "pitch": player.pitch, "crouched": player.crouched,
		"prone": player.prone, "ladder": player.on_ladder, "door": player.aimed_door(), "open": world.site.doors.filter(func(d: Site.Door) -> bool: return d.target != 0.0).map(func(d: Site.Door) -> Array: return [d.index, d.angle]),
		"flight": players != null and players._flight != null, "players": others, "fps": Engine.get_frames_per_second(), "draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
	}


func _shoot(w: int) -> void:
	var net := world.module(&"net")
	var players := world.module(&"players")
	var eye := world.player.camera.global_position
	var way := -world.player.camera.global_basis.z
	var h: Dictionary = players.hit(eye, eye + way * 100.0)
	_shots += 1
	net.send({"t": "fire", "w": w, "o": _list(eye), "d": _list(way), "s": _shots})
	var land := {"t": "land", "s": _shots, "p": _list(eye + way * 50.0), "g": []}
	var zombies := world.module(&"zombies")
	var z: Dictionary = zombies.hit(eye, eye + way * (h.dist if h else 100.0)) if zombies else {}
	if z:
		land.p = _list(z.position)
		land.z = zombies.shot(z, way, Guns.id(w))
	elif h:
		land.p = _list(h.position)
		land.hit = h.id
		players.struck(h.id, h.part, h.position, way, w)
	net.send(land)


## The numbers of JSON are floats here; the server takes 1 as a number of a gun, but not 1.0.
static func _whole(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(_whole)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _whole(value[key])
		return out
	return value


static func _list(v: Vector3) -> Array:
	return [v.x, v.y, v.z]
