class_name WorksCollapse
extends Node3D
## The sacks that fall from a damaged wall (#128): each flies on a curve to its place on the ground, tumbles, and comes to rest exactly as
## layout.gd puts it there. Sand runs out of new tears. It is only a picture: the body of the wall changes at once, and `works` decides what lies.
## The sacks in the air have the mesh and the material of the walls, so no new render pipeline.

const MOST := 40                  ## sacks in the air; the others are at their place at once
const G := 9.8
const TEARS := 12                 ## streams of sand
const RUNS := 4.0                 ## s
const GRAIN := 0.1                ## s between two grains of a stream
const REST := 1.5                 ## s: a sack without a place of its own lies, then it sinks
const SINK := 1.2                 ## s
const HEAP_SINK := 3.0            ## s: an old heap
const DEEP := 0.35                ## m
const BURST := 0.6                ## of the whole health in one blow
const THUDS := 5                  ## sounds of one fall

class Flight:
	var piece: int                ## it waits for its last sack, 0 = nobody waits
	var shape: int
	var four: Color
	var from: Transform3D
	var to: Transform3D
	var wait: float
	var t := 0.0
	var up: float                 ## m/s
	var length: float             ## s to the ground
	var axis: Vector3
	var turns: float
	var thud: bool
	var landed := false
	var sinks := -1.0             ## s that it lies before it sinks, -1 = it stays
	var sink := SINK

class Tear:
	var at: Vector3
	var way: Vector3
	var left := RUNS
	var next := 0.0

var flights: Array[Flight] = []
var tears: Array[Tear] = []
var done: Callable                ## (id): the last sack of this piece lies
var _world: World
var _nodes: Dictionary[int, MultiMeshInstance3D] = {}      ## shape -> the sacks in the air
var _rng := RandomNumberGenerator.new()


func setup(world: World) -> void:
	_world = world


## `gone` = the sacks that leave a wall, `lies` = the new ones on the ground, both in the world. `out` = the way of the blow. With little room only the
## upper ones fly. False = no room: the picture changes at once.
func fall(id: int, gone: Array, lies: Array, out: Vector3, hard: bool) -> bool:
	var room := (MOST - flights.size()) / 2      # the next pieces that fall in this moment get a part too
	if gone.is_empty() or room < 3:
		return false
	_rng.seed = hash([id, gone.size()])
	var top := -INF
	for s: WorksLayout.Sack in gone:
		top = maxf(top, s.pose.origin.y)
	var middle := Vector3.ZERO
	var thuds := 0
	# the uppermost fly to the places on the ground, the others lie for a moment and sink
	gone.sort_custom(func(a: WorksLayout.Sack, b: WorksLayout.Sack) -> bool: return a.pose.origin.y > b.pose.origin.y)
	gone = gone.slice(0, room)
	for i in gone.size():
		var s: WorksLayout.Sack = gone[i]
		middle += s.pose.origin / gone.size()
		var f := Flight.new()
		f.piece = id
		f.from = s.pose
		if i < lies.size():
			f.shape = lies[i].shape
			f.four = lies[i].four
			f.to = lies[i].pose
		else:
			f.piece = 0
			f.shape = s.shape
			f.four = Color(s.four.r, 0.6, 0.4, 0.5)
			f.sinks = REST
			var far := _rng.randf_range(1.0, 3.2) if hard else _rng.randf_range(0.5, 1.1)
			var beside := out.cross(Vector3.UP) * _rng.randf_range(-0.6, 0.6)
			f.to = Transform3D(s.pose.basis.rotated(Vector3.UP, _rng.randf_range(-1.0, 1.0)), _ground(s.pose.origin + out * far + beside))
		f.wait = _rng.randf_range(0.0, 0.08) if hard else (top - s.pose.origin.y) * 0.6 + _rng.randf_range(0.0, 0.25)
		f.up = _rng.randf_range(2.5, 6.0) if hard else _rng.randf_range(0.2, 1.1)
		var drop := maxf(0.02, f.from.origin.y - f.to.origin.y)
		f.length = (f.up + sqrt(f.up * f.up + 2.0 * G * drop)) / G
		f.axis = Vector3.UP.cross(f.to.origin - f.from.origin).normalized()
		if f.axis == Vector3.ZERO:
			f.axis = Vector3.RIGHT
		f.turns = float(_rng.randi_range(1, 2) if hard else int(drop > 0.5 and _rng.randf() < 0.6)) * TAU
		f.thud = thuds < THUDS and i % 2 == 0
		thuds += int(f.thud)
		flights.append(f)
	_dust(middle, out, 16 if hard else 5, 2.4 if hard else 1.0)
	_sound("dig_soil_fall", middle, 1.0, _rng.randf_range(0.7, 0.85))
	if hard:
		_sound("dirt_rain", middle, 0.9, 1.0)
		_sand(middle, out, 26, 5.0)
	else:
		_sound("cloth", middle, 0.8, 0.8)
	set_process(true)
	return true


## An old heap goes into the ground. `lies` = its sacks in the world.
func sink(lies: Array) -> void:
	for s: WorksLayout.Sack in lies:
		if flights.size() >= MOST:
			return
		var f := Flight.new()
		f.shape = s.shape
		f.four = s.four
		f.from = s.pose
		f.to = s.pose
		f.landed = true
		f.sinks = 0.0
		f.sink = HEAP_SINK
		flights.append(f)
	set_process(true)


## Sand runs out of a new tear at `at`.
func tear(at: Vector3, way: Vector3) -> void:
	if tears.size() >= TEARS:
		tears.pop_front()
	var one := Tear.new()
	one.at = at
	one.way = way
	tears.append(one)
	_sound("dig_soil_fall", at, 0.35, _rng.randf_range(1.1, 1.4))
	set_process(true)


## A piece goes away or changes again: its sacks in the air are nobody's.
func forget(id: int) -> void:
	for f in flights:
		if f.piece == id:
			f.piece = 0
			f.sinks = 0.0


func clear() -> void:
	flights.clear()
	tears.clear()
	_draw()


func _process(delta: float) -> void:
	var waits := {}
	var over := {}
	var lie := flights.filter(func(f: Flight) -> bool:
		if f.wait > 0.0:
			f.wait -= delta
		else:
			f.t += delta
		if not f.landed and f.t >= f.length:
			f.landed = true
			if f.thud:
				_sound("body_fall" if f.sinks < 0.0 else "nade_bounce_soft", f.to.origin, 0.5, _rng.randf_range(0.85, 1.15))
			_dust(f.to.origin, Vector3.UP, 1, 0.5)
		if f.piece:
			waits[f.piece] = waits.get(f.piece, false) or f.t < f.length + _roll(f)
		return f.sinks < 0.0 or f.t < f.length + _roll(f) + f.sinks + f.sink)
	flights.assign(lie)
	for id: int in waits:
		if not waits[id]:
			over[id] = true
	if over:                              # all of them lie as the wall draws them
		flights.assign(flights.filter(func(f: Flight) -> bool: return not over.has(f.piece)))
		for id: int in over:
			done.call(id)
	for one in tears:
		one.left -= delta
		one.next -= delta
		if one.next <= 0.0:
			one.next += GRAIN
			_sand(one.at, one.way * 0.35 + Vector3.DOWN, 1, 0.5)
	tears.assign(tears.filter(func(one: Tear) -> bool: return one.left > 0.0))
	_draw()
	if flights.is_empty() and tears.is_empty():
		set_process(false)


## s that it still rolls on the ground.
static func _roll(f: Flight) -> float:
	return 0.35 if f.length > 0.0 else 0.0


## The pose of a sack now: a throw to 4/5 of its way, then one low bounce to the end of it.
static func pose_of(f: Flight) -> Transform3D:
	if f.length <= 0.0 or f.t >= f.length + _roll(f):
		var down := clampf((f.t - f.length - _roll(f) - f.sinks) / f.sink, 0.0, 1.0) * DEEP if f.sinks >= 0.0 else 0.0
		return Transform3D(f.to.basis, f.to.origin + Vector3.DOWN * down)
	var a := f.from.origin
	var b := f.to.origin
	if f.t < f.length:
		var k := f.t / f.length
		var at := a.lerp(b, 0.8 * k)
		at.y = a.y + f.up * f.t - 0.5 * G * f.t * f.t
		var turned := Basis(f.from.basis.get_rotation_quaternion().slerp(f.to.basis.get_rotation_quaternion(), k * k)) * Basis.from_scale(f.to.basis.get_scale())
		return Transform3D(turned.rotated(f.axis, f.turns * k), at)
	var r := (f.t - f.length) / _roll(f)
	var at := a.lerp(b, 0.8 + 0.2 * (1.0 - (1.0 - r) * (1.0 - r)))
	at.y = b.y + 0.05 * sin(PI * minf(1.0, r * 1.6)) * float(r < 0.625)
	var flat := 1.0 - 0.22 * (1.0 - r) * sin(PI * minf(1.0, r * 3.0))      # it hits the ground and gives way
	return Transform3D(f.to.basis * Basis.from_scale(Vector3(1.0, flat, 1.0)), at)


func _draw() -> void:
	var works: Node = get_parent()
	var sacks: Sacks = works.sacks()
	if sacks == null:
		return
	var runs: Dictionary[int, PackedFloat32Array] = {}
	for f in flights:
		if not runs.has(f.shape):
			runs[f.shape] = PackedFloat32Array()
		runs[f.shape].append_array(WorksHeap.instance(pose_of(f), f.four))
	for shape in _nodes:
		if not runs.has(shape):
			_nodes[shape].visible = false
	for shape in runs:
		var node: MultiMeshInstance3D = _nodes.get(shape)
		if node == null:
			node = MultiMeshInstance3D.new()
			node.multimesh = MultiMesh.new()
			node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			node.multimesh.use_custom_data = true
			node.multimesh.mesh = sacks.sack(shape, 1)
			node.multimesh.instance_count = MOST
			node.multimesh.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_nodes[shape] = node
			add_child(node)
		var n := runs[shape].size() / 16
		runs[shape].resize(MOST * 16)
		node.multimesh.buffer = runs[shape]
		node.multimesh.visible_instance_count = n
		node.visible = true


# ---------------------------------------------------------------- the ground, the sand and the sounds

func _ground(at: Vector3) -> Vector3:
	var hit := _world.ray(at + Vector3.UP * 0.6, at + Vector3.DOWN * 4.0, Site.LAYER_WORLD)
	return hit.position if hit and not hit.collider.has_meta("work") else Vector3(at.x, at.y - 1.0, at.z)


func _dust(at: Vector3, way: Vector3, n: int, size: float) -> void:
	_particles({"n": n, "p": at, "v": way * 0.8 + Vector3.UP * 0.3, "spread": 0.7, "tile": 18, "color": 0xb8a07a, "alpha": 0.4, "size": [size * 0.35, size], "life": [0.9, 1.9], "drag": 2.2, "jitter": size * 0.35})


func _sand(at: Vector3, way: Vector3, n: int, fast: float) -> void:
	_particles({"n": n, "p": at, "dir": way.normalized(), "cone": 0.35 if n == 1 else 1.0, "speed": [fast * 0.2, fast], "tile": 4, "color": 0xb79a6c, "size": 0.012, "life": 0.9, "gravity": 1.0, "drag": 0.5, "hold": true, "size_jitter": 0.5})


func _particles(spec: Dictionary) -> void:
	var fx := _world.module(&"fx")
	if fx and fx.has_method("particles"):
		fx.particles(spec)


func _sound(title: String, at: Vector3, level: float, rate: float) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, level, 0.0, null, rate)
