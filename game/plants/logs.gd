class_name Logs
extends Node3D
## The trunks that lie (src/game/logs.rs of the server): a body for all that walks, drives and flies, and the parts that cuts make. A part of SHORT m or less
## before a cut rolls aside. The page tells the server how thick and long a trunk is; the server tells the cuts.

const Trees := preload("res://plants/trees.gd")
const LEAST := 0.12                 ## m: a thinner trunk is only a stem in the grass
const TRUNK := 0.55                 ## this part of the length is a trunk, the rest is crown
const SHORT := 3
const NEAR := 70.0                  ## m round the player and round his vehicle: there the trunks have bodies
const MOST := 32
const EACH := 0.25                  ## s between two looks
const TELLS := 3.0                  ## s until the page asks the server once more to know a trunk
const PIECES := 96
const ASIDE := 2.2                  ## m: so far a short part rolls
const ROLLS := 0.9                  ## s
const LIES := 1.1                   ## rad: a tree that leans on a house is no trunk on the ground
const THIN := 0.3                   ## m: a BTR presses a thinner trunk flat, a thicker one stops it
const UPRIGHT := 1.8                ## m: lower, and the wheels of a BTR climb it
const UNIT := 0.01                  ## m: the mesh of a part is so small that its bark counts as a trunk in bark.gdshader

var rows: Dictionary[int, Array] = {}      ## tree -> [diameter cm, length dm, cuts]

var _world: World
var _trees: Trees
var _falls: Node3D
var _bodies: Dictionary[int, Array] = {}   ## tree -> [its pose, cuts, bodies]
var _asked: Dictionary[int, float] = {}
var _since: Dictionary[int, float] = {}    ## when a part of it began to roll
var _old: Dictionary[int, int] = {}        ## the cuts before the last ones
var _drawn: Dictionary[int, MultiMesh] = {}      ## kind of tree -> its parts
var _ends := MultiMesh.new()
var _clock := 0.0
var _wait := 0.0
var _due := false
var _rolls := 0.0


func setup(world: World, trees: Trees, falls: Node3D) -> void:
	_world = world
	_trees = trees
	_falls = falls


static func metres(long: int) -> int:
	return clampi(int(long / 10.0 * TRUNK), 1, 19)


## The parts of a trunk: [from, to, it rolled aside], m from the break.
static func parts(end: int, cuts: int) -> Array[Array]:
	var out: Array[Array] = []
	var from := 0
	for k in range(1, end):
		if cuts >> k & 1:
			out.append([from, k, k - from <= SHORT])
			from = k
	out.append([from, end, false])
	return out


## m of the trunk of tree `id` that the cuts took from the tree.
func off(id: int) -> int:
	var cuts: int = rows[id][2] if rows.has(id) else 0
	return parts(20, cuts)[-1][0]


func set_server(list: Array) -> void:
	rows.clear()
	_old.clear()
	_since.clear()
	take(list, false)


## [tree, diameter, length, cuts, ...]
func take(list: Array, new := true) -> void:
	for k in range(0, list.size(), 4):
		var id := int(list[k])
		var was: int = rows[id][2] if rows.has(id) else 0
		rows[id] = [int(list[k + 1]), int(list[k + 2]), int(list[k + 3])]
		if new and rows[id][2] != was:
			_old[id] = was
			_since[id] = _clock
			_rolls = _clock + ROLLS + 0.1
			var t: Trees.Plant = _trees.by_id.get(id)
			if t:
				var at := point(t, off(id))
				_falls._play("tree_crack", at, 0.7, 1.2)
				_falls._particles({"n": 30, "p": at, "jitter": t.r, "dir": Vector3.UP, "cone": 1.3, "speed": [0.6, 2.8], "tile": _falls.SHARD, "color": 0xc9a878, "size": 0.012, "life": 1.0, "gravity": 1.0, "drag": 0.8, "stretch": 0.2, "hold": true})
	_changed()


func forget(id: int) -> void:
	if rows.erase(id):
		_old.erase(id)
		_since.erase(id)
		_changed()


func _changed() -> void:
	_due = true
	_wait = 0.0
	_falls._wood_due = true


## The place `s` m from the break along the trunk.
func point(t: Trees.Plant, s: float) -> Vector3:
	return t.point(t.fall.z + t.fall.w + s)


## The trunk lies, and it is thick enough.
func lies(t: Trees.Plant) -> bool:
	return t.down and 2.0 * t.r >= LEAST and _falls.state.get(t.id, Vector3i.ZERO).x == _falls.FELLED and Vector2(t.fall.x, t.fall.y).length() >= LIES and not _falls._moving.has(t)


## The row of tree `t`: that of the server, or its own measure until it comes.
func row(t: Trees.Plant) -> Array:
	return rows.get(t.id, [clampi(roundi(200.0 * t.r), 12, 150), clampi(roundi(10.0 * t.h), 20, 350), 0])


## Where a short part comes to rest: [place, the way of its axis].
func _aside(t: Trees.Plant, from: float, to: float) -> Array:
	var d := Vector3(t.fall.x, 0, t.fall.y).normalized()
	var side := Vector3(-d.z, 0, d.x) * (1.0 if (t.id + int(from)) % 2 else -1.0) * (ASIDE + 0.3 * (int(from) % 3))
	var a := point(t, from) + side
	var b := point(t, to) + side
	a.y = _trees.floor_at(Vector3(a.x, t.at.y, a.z)) + 0.9 * t.r
	b.y = _trees.floor_at(Vector3(b.x, t.at.y, b.z)) + 0.9 * t.r
	return [a, b]


# ---------------------------------------------------------------- the bodies
func _physics_process(delta: float) -> void:
	if _trees == null:
		return
	_clock += delta
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EACH
	var eyes: Array[Vector3] = []
	if _world.player:
		eyes.append(_world.player.global_position)
	for v: Array in _falls._vehicles.values():
		if v[3]:
			eyes.append(v[0])
	var near: Array[Array] = []
	for t: Trees.Plant in _falls._broken:
		if not lies(t):
			continue
		var least := INF
		for e in eyes:
			least = minf(least, Vector2(t.at.x - e.x, t.at.z - e.z).length())
		if least < NEAR:
			near.append([least, t])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var wanted := {}
	for n in near.slice(0, MOST):
		wanted[n[1].id] = n[1]
	for id: int in _bodies.keys():
		if not wanted.has(id) or _bodies[id][0] != wanted[id].fall or _bodies[id][1] != row(wanted[id])[2]:
			for b: Node in _bodies[id][2]:
				b.queue_free()
			_bodies.erase(id)
	var tells: Array = []
	for t: Trees.Plant in wanted.values():
		if not _bodies.has(t.id):
			_give(t)
		if not rows.has(t.id) and _clock - _asked.get(t.id, -9.0) > TELLS and tells.size() < 24:
			_asked[t.id] = _clock
			tells.append_array([t.id, row(t)[0], row(t)[1]])
	if tells:
		var net := _world.module(&"net")
		if net and net.mode == "play":
			net.send({"t": "logs", "f": tells})
		elif net == null or net.mode == "":
			for k in range(0, tells.size(), 3):
				rows[tells[k]] = [tells[k + 1], tells[k + 2], 0]


func _give(t: Trees.Plant) -> void:
	var r := row(t)
	var list: Array[StaticBody3D] = []
	var solid := func(a: Vector3, b: Vector3, layer: int) -> bool:
		var shape := CylinderShape3D.new()
		shape.radius = t.r
		shape.height = a.distance_to(b)
		var pose := Transform3D(Basis(Quaternion(Vector3.UP, a.direction_to(b))), (a + b) / 2.0)
		# it never comes to be inside a vehicle: that would throw it away
		var ask := PhysicsShapeQueryParameters3D.new()
		ask.shape = shape
		ask.transform = pose
		ask.collision_mask = Chassis.LAYER
		if not get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty():
			return false
		var body := StaticBody3D.new()
		body.collision_layer = layer
		body.collision_mask = 0
		body.transform = pose
		body.set_meta("surface", "wood")
		body.set_meta("log", t.id)
		var node := CollisionShape3D.new()
		node.shape = shape
		body.add_child(node)
		list.append(body)
		return true
	var good := true
	if t.fall.z > 0.4:
		good = solid.call(t.over(0.0), t.over(t.fall.z), Site.LAYER_WORLD)
	for p in parts(metres(r[1]), r[2]):
		if p[2]:
			var ends := _aside(t, p[0], p[1])
			solid.call(ends[0], ends[1], Trees.LAYER_TRUNKS)      # for the feet of the player only: the way is free
		elif good:
			good = solid.call(point(t, p[0]), point(t, p[1]), Site.LAYER_WORLD)
			for s in range(p[0], p[1], 2):
				list.append(_stop(t, point(t, s), point(t, mini(s + 2, p[1]))))
	if not good:                         # the next look tries it again
		for b in list:
			b.free()
		return
	for b in list:
		add_child(b)
	_bodies[t.id] = [t.fall, r[2], list]


## What a vehicle meets: the boughs under the trunk count, so its nose hits an upright side. A round trunk at the height of the windscreen would press
## a car into the ground and lift the bow of a BTR.
func _stop(t: Trees.Plant, a: Vector3, b: Vector3) -> StaticBody3D:
	var low := minf(_trees.floor_at(Vector3(a.x, t.at.y, a.z)), _trees.floor_at(Vector3(b.x, t.at.y, b.z))) - 0.2
	var high := maxf(maxf(a.y, b.y) + t.r, low + UPRIGHT)
	var body := StaticBody3D.new()
	body.collision_layer = Trees.LAYER_STOPS
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0 * t.r, high - low, Vector2(b.x - a.x, b.z - a.z).length())
	node.shape = shape
	body.add_child(node)
	body.transform = Transform3D(Basis(Vector3.UP, atan2(b.x - a.x, b.z - a.z)), Vector3((a.x + b.x) / 2.0, (low + high) / 2.0, (a.z + b.z) / 2.0))
	return body


# ---------------------------------------------------------------- the parts that are seen
func _process(_delta: float) -> void:
	if _trees and (_due or _clock < _rolls):
		_due = false
		_draw_parts()


func _draw_parts() -> void:
	var count: Dictionary[int, int] = {}
	var ends := 0
	if _ends.mesh == null:
		_ends = _falls.end_faces(2 * PIECES)
	for id in rows:
		var t: Trees.Plant = _trees.by_id.get(id)
		if t == null or not t.shown or not t.down or rows[id][2] == 0:
			continue
		var was: Dictionary = {}
		for p in parts(20, _old.get(id, rows[id][2])):
			if p[2]:
				was[p[0]] = p[1]
		var u := smoothstep(0.0, 1.0, (_clock - _since.get(id, -9.0)) / ROLLS)
		for p in parts(20, rows[id][2]).slice(0, -1):
			var a := point(t, p[0])
			var b := point(t, p[1])
			var turn := 0.0
			if p[2]:
				var k: float = 1.0 if was.get(p[0], -1) == p[1] else u
				var to := _aside(t, p[0], p[1])
				turn = k * ASIDE / t.r
				a = a.lerp(to[0], k)
				b = b.lerp(to[1], k)
			var n: int = count.get(t.kind, 0)
			if n >= PIECES or ends >= 2 * PIECES:
				break
			count[t.kind] = n + 1
			var bark := _trees.bark_at(t, t.fall.z)
			var r: float = bark.y * (1.0 - 0.4 * p[0] / t.h)
			var x := a.direction_to(b)
			var y := (Vector3.UP - x * x.y).normalized().rotated(x, turn)
			var z := x.cross(y)
			var multi := _parts_of(t.kind)
			multi.set_instance_transform(n, Transform3D(Basis(x * a.distance_to(b), y * r, z * r) * (1.0 / UNIT), (a + b) / 2.0))
			multi.set_instance_custom_data(n, Color(t.hash * 0.999, 1.0, 1.0, 1.0))
			multi.set_instance_color(n, Color(1.0, 0.0, 9999.0, 1.0))      # `fall` over its top: it does not bend, and no wind moves it
			for k in 2:
				var out := x if k else -x
				_ends.set_instance_transform(ends, Transform3D(Basis(y, out, y.cross(out)).scaled_local(Vector3(r, r, r) * 0.98), b if k else a))
				ends += 1
	for kind in _drawn:
		_drawn[kind].visible_instance_count = count.get(kind, 0)
	_ends.visible_instance_count = ends


func _parts_of(kind: int) -> MultiMesh:
	if not _drawn.has(kind):
		var multi: MultiMesh = _trees.bark_parts(kind, PIECES, UNIT)
		_drawn[kind] = multi
	return _drawn[kind]
