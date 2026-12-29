class_name SectorTask
extends Node3D
## The other way to end stage 2 when players come back to a sector (#158): `stage.task` = {k, p, on, gate, folk, failed}. `rescue`: a player leads
## one of the survivors `folk` from `p` to the `gate`. `pump`: the two switches at `p` start the pump, `on` = 1 for each that works. To shut the
## holes works all the time too. This node stands the switches and the gate in the world, and says where the player must go.

const SWITCH := 8                  ## a switch has this number and more in the place of the number of a hole
const SWITCH_S := 8.0              ## s of work for one player
const SHOWS := 130.0               ## m: from here on a switch and a gate have their boards
const AT_GATE := 12.0              ## m: so near to the gate was who saved the stage
const HUM := 9.0                   ## s that the pump is heard
const AREA := AABB(Vector3(-3, -1, -3), Vector3(6, 6, 6))
const LAMP := Vector3(0, 1.95, -0.16)

class Thing:
	var kind := ""                   ## switch, gate
	var at := Vector3.ZERO
	var turn := 0.0
	var on := false
	var lever := 0.0                 ## 0 off .. 1 on
	var drawn := -1.0
	var node: MultiMeshInstance3D
	var lamp: Object

var things: Dictionary[String, Thing] = {}      ## "sector number"

var _world: World
var _look_in := 0.0
var _hums: Array[Array] = []       ## [voice, s]


func _init(world: World) -> void:
	_world = world
	name = "Tasks"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


# ---------------------------------------------------------------- what the server says

static func of(s: Sectors.Sector) -> Dictionary:
	return of_stage(s.stage)


static func of_stage(stage: Dictionary) -> Dictionary:
	var task: Variant = stage.get("task")
	return task if task is Dictionary and task.get("k") in ["rescue", "pump"] else {}


static func _point(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


static func places(task: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	out.assign(task.get("p", []).map(_point))
	return out


static func _on(task: Dictionary, k: int) -> bool:
	var on: Array = task.get("on", [])
	return k < on.size() and int(on[k]) == 1


## The switch at `feet` that a hand can work at: its number for `dig`, −1 = none.
static func switch_at(s: Sectors.Sector, feet: Vector3) -> int:
	var task := of(s)
	if task.get("k") != "pump" or int(s.stage.n) != 2:
		return -1
	var list := places(task)
	for k in list.size():
		if not _on(task, k) and SectorWork._near(list[k], feet, SectorWork.HOLE_R):
			return SWITCH + k
	return -1


## What the player must do now, {} = only the holes are left: {k, step (fetch, go, pump), on, points [[mark, place]], least (m)}.
## `folk` = the survivors of this page by number.
static func state(s: Sectors.Sector, feet: Vector3, folk: Dictionary) -> Dictionary:
	var task := of(s)
	if task.is_empty() or task.get("failed", false):
		return {}
	var points: Array[Array] = []
	var out := {"k": task.k}
	if task.k == "pump":
		out.step = "pump"
		var list := places(task)
		out.on = range(list.size()).map(func(k: int) -> bool: return _on(task, k))
		for k in list.size():
			if not out.on[k]:
				points.append(["switch", list[k]])
	else:
		var led := false
		var near := INF
		var ids: Array = task.get("folk", [])
		for id: Variant in ids:
			var n: Survivor = folk.get(int(id))
			if n == null or n.state == "dead":
				continue
			if n.state != "down" and task.has("gate"):
				near = minf(near, Vector2(n.position.x - task.gate[0], n.position.z - task.gate[2]).length())
			if n.state in ["follow", "ride"]:
				led = true
			elif n.state != "down":      # who lies wounded has a mark of his own
				points.append(["folk", n.position])
		if ids.is_empty():
			for p in places(task):
				points.append(["folk", p])
		if led:
			points.push_front(["gate", _point(task.gate)])
		out.step = "go" if led else "fetch"
		out.near = near
	out.points = points
	var least := INF
	for p in points.slice(0, 1) if out.step == "go" else points:
		least = minf(least, Vector2(p[1].x - feet.x, p[1].z - feet.z).length())
	out.least = least
	return out


## Stage 3 begins after `was`, the stage before: "pump" or "rescue" = the task won, "" = the holes. The server does not say it. `near` = m from the
## gate to the nearest living survivor at the last look.
static func won(was: Dictionary, near: float) -> String:
	var task: Variant = was.get("task")
	if not task is Dictionary or task.get("failed", false) or int(was.get("n", 0)) != 2:
		return ""
	if task.k == "rescue":
		return "rescue" if near < AT_GATE else ""
	var worked: Array = was.get("work", []).map(func(w: Array) -> int: return int(w[0]))
	return "pump" if range(2).all(func(k: int) -> bool: return _on(task, k) or SWITCH + k in worked) else ""


# ---------------------------------------------------------------- the things in the world

## The sector has a new stage. What already stands stays until nobody is near.
func take(s: Sectors.Sector, worked := "") -> void:
	var task := of(s)
	if task.is_empty():
		if worked == "pump":
			for k in 2:
				var one: Thing = things.get("%s %d" % [s.id, k])
				if one:
					_turn(one, true)
			_hum(s)
		return
	if task.k == "pump":
		var list := places(task)
		for k in list.size():
			var one := _thing("%s %d" % [s.id, k], "switch", list[k], s.sp)
			_turn(one, _on(task, k))
	elif task.has("gate"):
		_thing("%s gate" % s.id, "gate", _point(task.gate), places(task)[0] if places(task) else s.sp)


## `to` = its front looks there.
func _thing(key: String, kind: String, at: Vector3, to: Vector3) -> Thing:
	if not things.has(key):
		var made := Thing.new()
		made.kind = kind
		made.at = at
		made.turn = atan2(at.x - to.x, at.z - to.z)
		things[key] = made
	return things[key]


func _turn(one: Thing, on: bool) -> void:
	if on and not one.on and one.node:
		var audio := _world.module(&"audio")
		if audio:
			audio.play("switch", one.at + Vector3(0, 1.3, 0))
			audio.play("heavy_hit_metal", one.at + Vector3(0, 1.3, 0), 0.25)
	one.on = on


## The pump runs up at the strongpoint.
func _hum(s: Sectors.Sector) -> void:
	var audio := _world.module(&"audio")
	if audio == null or s.sp.distance_to(_world.player.position) > SHOWS:
		return
	audio.play("water_in", s.sp)
	var voice: Object = audio.voice("flat_wash_loop", s.sp + Vector3(0, 1, 0), {"loop": true, "volume": 1.0, "fade": 1.5, "rate": 0.7})
	if voice:
		_hums.append([voice, HUM])


func clear() -> void:
	for key: String in things.keys():
		_drop(key)
	for h in _hums:
		h[0].stop(0.2)
	_hums.clear()


func _drop(key: String) -> void:
	var one := things[key]
	if one.lamp:
		one.lamp.end()
	if one.node:
		one.node.queue_free()
	things.erase(key)


func step(delta: float, eye: Vector3, rows: Dictionary) -> void:
	for i in range(_hums.size() - 1, -1, -1):
		_hums[i][1] -= delta
		if _hums[i][1] <= 0.0:
			_hums[i][0].stop(2.0)
			_hums.remove_at(i)
	if things.is_empty():
		return
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.5
		_look(eye, rows)
	for key in things:
		var one := things[key]
		if one.node:
			one.lever = move_toward(one.lever, float(one.on), delta / 0.25)
			if one.lever != one.drawn:
				one.drawn = one.lever
				Boards.fill(one.node, gate() if one.kind == "gate" else switch_box(one.lever))


func _look(eye: Vector3, rows: Dictionary) -> void:
	var works := _world.module(&"works")
	var lamps := _world.module(&"lamps")
	var environment := _world.module(&"environment")
	var dark: bool = environment != null and environment.night > 0.4
	for key: String in things.keys():
		var one := things[key]
		var far := one.at.distance_to(eye)
		var s: Sectors.Sector = rows.get(key.get_slice(" ", 0))
		if far > SHOWS + 20.0 and (s == null or of(s).is_empty()):
			_drop(key)
			continue
		if one.node == null and far < SHOWS and works:
			var sacks: Sacks = works.sacks()
			if sacks == null:
				works.load_models()
				continue
			var hit := _world.ray(one.at + Vector3(0, 2.0, 0), one.at + Vector3(0, -4.0, 0), Site.LAYER_WORLD)
			if hit:
				one.node = Boards.node(sacks, Transform3D(Basis(Vector3.UP, one.turn), hit.position), AREA)
				one.lever = float(one.on)
				add_child(one.node)
		# the lamp of a dead switch is out; that of the gate shows the way
		var shines := dark and one.node != null and (one.on or one.kind == "gate")
		if shines and one.lamp == null and lamps:
			one.lamp = lamps.flash(one.node.transform * (LAMP if one.kind == "switch" else Vector3(0, 2.75, -0.3)), "shoplamp", 0.6)
		elif not shines and one.lamp:
			one.lamp.end()
			one.lamp = null


## A cabinet on a post: its door stands open, the lever goes up when the switch is on.
static func switch_box(lever: float) -> Array[Array]:
	var out: Array[Array] = []
	var here := Transform3D()
	for x: float in [-0.17, 0.17]:
		Boards.add(out, here, Vector3(x, 0.55, 0.05), Vector3(0.06, 1.1, 0.06), Boards.DARK)
	Boards.add(out, here, Vector3(0, 1.35, 0.09), Vector3(0.5, 0.7, 0.03), Boards.WOOD)      # the back
	for x: float in [-0.25, 0.25]:
		Boards.add(out, here, Vector3(x, 1.35, 0.0), Vector3(0.025, 0.7, 0.2), Boards.WOOD - 1.0)
	for y: float in [1.0, 1.7]:
		Boards.add(out, here, Vector3(0, y, 0.0), Vector3(0.52, 0.025, 0.2), Boards.WOOD - 1.0)
	Boards.add(out, here, Vector3(0, 1.74, -0.03), Vector3(0.6, 0.03, 0.32), Boards.DARK)      # the roof
	Boards.add(out, here, Vector3(0, 1.35, 0.07), Vector3(0.4, 0.58, 0.012), Boards.INSIDE)
	Boards.add(out, Transform3D(Basis(Vector3.UP, -1.9), Vector3(-0.25, 1.35, -0.1)), Vector3(0.25, 0, 0), Vector3(0.5, 0.68, 0.02), Boards.WOOD + 1.0)      # the door
	for i in 3:
		Boards.add(out, here, Vector3(-0.12 + 0.12 * i, 1.55, 0.055), Vector3(0.06, 0.1, 0.03), Boards.WHITE)      # fuses
	Boards.add(out, here, Vector3(0, 1.24, 0.055), Vector3(0.12, 0.24, 0.02), Boards.DARK + 2.0)
	var arm := Transform3D(Basis(Vector3.RIGHT, lerpf(-0.85, 0.85, smoothstep(0.0, 1.0, lever))), Vector3(0, 1.24, 0.04))
	Boards.add(out, arm, Vector3(0, 0, -0.1), Vector3(0.035, 0.035, 0.2), Boards.DARK)
	Boards.add(out, arm, Vector3(0, 0, -0.2), Vector3(0.13, 0.05, 0.05), Boards.WHITE)
	return out


## Two posts with a beam, an open leaf at each, and a white arrow through the gate on a board.
static func gate() -> Array[Array]:
	var out: Array[Array] = []
	for x: float in [-1.0, 1.0]:
		Boards.add(out, Transform3D(), Vector3(2.0 * x, 1.5, 0), Vector3(0.18, 3.0, 0.18), Boards.DARK)
		var leaf := Transform3D(Basis(Vector3.UP, x * 1.85), Vector3(1.9 * x, 0, 0.1))
		for i in 6:
			Boards.add(out, leaf, Vector3(-x * (0.14 + 0.3 * i), 0.95, 0), Vector3(0.26, 1.7 + 0.05 * (i % 2), 0.03), Boards.WOOD + 0.5 * (i % 3))
		for y: float in [0.45, 1.5]:
			Boards.add(out, leaf, Vector3(-x * 0.9, y, 0.035), Vector3(1.8, 0.1, 0.035), Boards.DARK)
	Boards.add(out, Transform3D(), Vector3(0, 2.95, 0), Vector3(4.4, 0.16, 0.16), Boards.DARK)
	Boards.add(out, Transform3D(), Vector3(0, 2.5, -0.11), Vector3(0.9, 0.62, 0.03), Boards.DARK)
	Boards.add(out, Transform3D(), Vector3(0, 2.42, -0.13), Vector3(0.09, 0.36, 0.02), Boards.WHITE)
	for x: float in [-1.0, 1.0]:
		Boards.add(out, Transform3D(Basis(Vector3.BACK, x * 0.8), Vector3(0, 2.72, -0.13)), Vector3(0, -0.13, 0), Vector3(0.09, 0.3, 0.02), Boards.WHITE)
	return out


## [key, kind, on, it is drawn], for the tests.
func stats() -> Array:
	return things.keys().map(func(key: String) -> Array: return [key, things[key].kind, things[key].on, things[key].node != null])
