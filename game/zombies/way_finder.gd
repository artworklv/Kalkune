class_name WayFinder
extends Node
## The ways to the own player, from a worker (web/src/ways/index.js; headless Godot runs it as a process of Bun). It gets the
## triangles of the solid bodies round the player, piece by piece, and what changes there: a hole, a crater, a tile, a door.

const RADIUS := 62.0             ## m round the player: the search ends at 55 m of way
const LEAVE := 90.0              ## m: farther away a body leaves the memory of the worker
const PIECE := 27000             ## corners of one message: 0.3 MB
const SCAN := 0.002              ## s of a frame for the look at the bodies, at most
const ROUND := 30                ## frames for a look at all of them, after the first one
const AWAY := 40.0               ## m more than LEAVE to the nearest one: a look takes AWAY_ROUND frames
const AWAY_ROUND := 240
const WIDE := 300.0
const DOORS := 15.0              ## m that he goes before the doors round him are collected again
const EACH := 0.15               ## s between two questions for the ways
const WORKER := "waysWorker.js"

## A door leaf of the site or of a house of the territory.
class Leaf:
	var id: int
	var index := -1               ## of `Site.doors`
	var town: Object = null       ## a door of the module territory
	var middle: Vector3
	var told := []

	## Its angle, that to which it turns, it is gone.
	func state(site: Site) -> Array:
		if town:
			return [town.angle, town.target, town.broken]
		var d := site.doors[index]
		return [d.angle, d.target, d.gone]

class Solid:
	var id: int
	var at: int                   ## its place in `_solids`
	var node: CollisionShape3D
	var shape: Shape3D
	var box: AABB                 ## in the world
	var pieces := 0               ## that the worker has
	var known := false            ## the box is there

var leaves: Dictionary[int, Leaf] = {}
var doors: ZombieDoors            ## what a shut leaf costs
var places := 0                   ## for the tests: ways that came

var _world: World
var _solids: Array[Solid] = []
var _of_node: Dictionary[int, Solid] = {}
var _leaf_of: Dictionary[int, int] = {}      ## the shape of a door -> its leaf
var _dropped: Array[String] = []
var _queue: Array[Solid] = []
var _next := 0
var _at := 0                      ## the solid that the scan looks at
var _rounds := 0
var _eye := Vector3.INF
var _by: Array = []              ## the ids of the leaves within RADIUS + DOORS of `_by_at`
var _by_at := Vector3.INF
var _by_of := 0                  ## leaves when they were collected
var _look_in := 0.0
var _nearest := INF              ## m to the nearest body in this round
var _round := ROUND              ## frames of a round now
var _wait := 0.0
var _asking := false
var _busy := 0                    ## messages without an answer
var _pipe := {}
var _have := PackedByteArray()
var _sent := 0
var _answered := 0
var _doors: Dictionary[int, Array] = {}      ## the leaves that the worker does not know yet
var _turned: Array = []           ## … and those that moved
var _away: Array[int] = []        ## … and those whose tile went away
var _walls: Dictionary[int, Array] = {}      ## the sandbag walls that the worker knows, as ZombieWalls.row_of
var _built: Array = []            ## … those that are new or worn
var _fell: Array[int] = []        ## … and those that are gone

signal _native(id: int, bytes: PackedByteArray)


func setup(world: World) -> void:
	_world = world
	_collect(world)
	get_tree().node_added.connect(_on_added)
	get_tree().node_removed.connect(_on_removed)
	if not OS.has_feature("web"):
		var root := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
		_pipe = OS.execute_with_pipe("bun", [root.path_join("web/src/ways/native.js")], false)
		if _pipe.is_empty():
			push_error("zombies: no Bun for the native run")


func _exit_tree() -> void:
	if not _pipe.is_empty():
		OS.kill(_pipe.pid)


func _collect(node: Node) -> void:
	_on_added(node)
	for child in node.get_children():
		_collect(child)


# ---------------------------------------------------------------- the world of the worker

func _on_added(node: Node) -> void:
	if not node is CollisionShape3D or _of_node.has(node.get_instance_id()):
		return
	var body := node.get_parent() as StaticBody3D
	if body == null or body is AnimatableBody3D:
		return
	if body.has_meta("door") or body.has_meta("town_door"):
		_add_leaf(body, node)
		return
	if body.collision_layer & Site.LAYER_WORLD == 0 or body.has_meta("work"):      # a sandbag wall: `_look_at_walls`
		return
	_next += 1
	var s := Solid.new()
	s.id = _next
	s.at = _solids.size()
	s.node = node
	_solids.append(s)
	_of_node[node.get_instance_id()] = s


func _on_removed(node: Node) -> void:
	if not node is CollisionShape3D:
		return
	# a tile that comes again makes new doors: the old ones would stay shut in the memory of the worker for ever
	if _leaf_of.has(node.get_instance_id()):
		var id := _leaf_of[node.get_instance_id()]
		_leaf_of.erase(node.get_instance_id())
		leaves.erase(id)
		if not _doors.erase(id):
			_away.append(id)
		return
	var s: Solid = _of_node.get(node.get_instance_id())
	if s:
		_forget(s)
		# at once: without zombies there is no scan, and the list would grow with each tile
		var end: Solid = _solids.pop_back()
		if end != s:
			_solids[s.at] = end
			end.at = s.at
		_of_node.erase(node.get_instance_id())


func _add_leaf(body: StaticBody3D, node: CollisionShape3D) -> void:
	var leaf := Leaf.new()
	var pose := body.transform
	var box := AABB((node.shape as BoxShape3D).size / -2.0 + node.position, (node.shape as BoxShape3D).size)
	if body.has_meta("door"):
		leaf.index = body.get_meta("door")
		var door := _world.site.doors[leaf.index]
		if door.hatch:
			return
		leaf.id = leaf.index
		pose = door.closed
		box = door.box
	else:
		leaf.town = body.get_meta("town_door")
		_next += 1
		leaf.id = 100000 + _next
		pose = Transform3D(Basis(Vector3.UP, leaf.town.yaw), leaf.town.hinge)
	leaf.middle = pose * box.get_center()
	leaves[leaf.id] = leaf
	_leaf_of[node.get_instance_id()] = leaf.id
	var b := pose.basis
	_doors[leaf.id] = [leaf.id, [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z], _list(pose.origin), _list(box.position), _list(box.end)]


static func _list(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _forget(s: Solid) -> void:
	for i in s.pieces:
		_dropped.append("%d:%d" % [s.id, i])
	s.pieces = 0
	_queue.erase(s)


static func _faces(s: Solid) -> PackedVector3Array:
	var faces := PackedVector3Array()
	if s.shape is ConcavePolygonShape3D:
		faces = s.shape.get_faces()
	elif s.shape is BoxShape3D:
		var mesh := BoxMesh.new()
		mesh.size = s.shape.size
		faces = mesh.get_faces()
	elif s.shape is CylinderShape3D or s.shape is CapsuleShape3D:
		var mesh := CylinderMesh.new()
		mesh.top_radius = s.shape.radius
		mesh.bottom_radius = s.shape.radius
		mesh.height = s.shape.height
		mesh.radial_segments = 8
		mesh.rings = 0
		faces = mesh.get_faces()
	elif s.shape is ConvexPolygonShape3D:
		faces = s.shape.get_debug_mesh().get_faces()
	var to := s.node.global_transform
	return faces if to == Transform3D.IDENTITY else to * faces


## The box of the faces: the engine measures it faster than a loop here.
static func _box(faces: PackedVector3Array) -> AABB:
	if faces.size() < 3:
		return AABB()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = faces
	var tool := SurfaceTool.new()
	tool.create_from_arrays(a)
	return tool.get_aabb()


## Looks at some of the bodies: new ones, those that changed, those that came near or are far now.
func _scan(eye: Vector3) -> void:
	if eye.distance_squared_to(_eye) > 400.0:      # a new life or a jump: look at all of them soon
		_round = ROUND
	_eye = eye
	var until := Time.get_ticks_usec() + int(SCAN * 1e6)
	var most := _solids.size() if _rounds == 0 else _solids.size() / _round + 1
	while most > 0 and Time.get_ticks_usec() < until:
		most -= 1
		if _at >= _solids.size():
			_at = 0
			_rounds += 1
			_round = AWAY_ROUND if _nearest > LEAVE + AWAY else ROUND
			_nearest = INF
			if _solids.is_empty():
				return
		var s := _solids[_at]
		_at += 1
		var on: bool = not s.node.disabled and s.node.get_parent().collision_layer & Site.LAYER_WORLD != 0
		if s.node.shape != s.shape or not s.known:
			_forget(s)
			s.shape = s.node.shape
			s.known = true
			s.box = _box(_faces(s)) if s.shape else AABB()
		var d := Vector2(maxf(maxf(s.box.position.x - eye.x, eye.x - s.box.end.x), 0.0), maxf(maxf(s.box.position.z - eye.z, eye.z - s.box.end.z), 0.0)).length()
		if s.box.size.x < WIDE and s.box.size.z < WIDE:      # not the ground
			_nearest = minf(_nearest, d)
		if s.pieces and (not on or d > LEAVE):
			_forget(s)
		elif on and s.shape and s.pieces == 0 and d < RADIUS and not s in _queue:
			_queue.append(s)


## One message with what is new.
func _tell() -> void:
	var add := []
	var size := 0
	while _queue and size < PIECE:
		var s: Solid = _queue.pop_front()
		var faces := _faces(s)
		size += faces.size()
		for i in ceili(faces.size() / float(PIECE)):
			add.append(["%d:%d" % [s.id, i], Marshalls.raw_to_base64(faces.slice(i * PIECE, (i + 1) * PIECE).to_byte_array())])
			s.pieces = i + 1
	if add.is_empty() and _dropped.is_empty() and _doors.is_empty() and _turned.is_empty() and _away.is_empty() and _built.is_empty() and _fell.is_empty():
		return
	var question := {"op": "world", "add": add, "drop": _dropped.duplicate(), "doors": _doors.values(), "turn": _turned.duplicate(), "away": _away.duplicate(), "walls": _built.duplicate(), "fell": _fell.duplicate()}
	_built.clear()
	_fell.clear()
	_dropped.clear()
	_doors.clear()
	_turned.clear()
	_away.clear()
	await _ask(question)


## The worker knows all that is near.
func complete() -> bool:
	return _rounds > 0 and _queue.is_empty() and _busy == 0


func _gather(eye: Vector3) -> void:
	if _by_of == leaves.size() and Vector2(eye.x - _by_at.x, eye.z - _by_at.z).length_squared() < DOORS * DOORS:
		return
	_by_of = leaves.size()
	_by_at = eye
	_by.clear()
	for id in leaves:
		var middle := leaves[id].middle
		if absf(middle.x - eye.x) < RADIUS + DOORS and absf(middle.z - eye.z) < RADIUS + DOORS:
			_by.append(id)


## No door is near `at`, as far as this knows: it knows only those round the player.
func no_doors(at: Vector3) -> bool:
	return _by.is_empty() and _by_of == leaves.size() and absf(at.x - _by_at.x) < RADIUS and absf(at.z - _by_at.z) < RADIUS


## The next `step` may ask for the ways: it needs a list of now.
func due(delta: float) -> bool:
	return _wait <= delta and not _asking


## The doors that moved.
func _look_at_doors(eye: Vector3) -> void:
	_gather(eye)
	for id in _by:
		if not leaves.has(id):
			continue
		var leaf := leaves[id]
		if absf(leaf.middle.x - eye.x) > RADIUS or absf(leaf.middle.z - eye.z) > RADIUS:
			continue
		var now := leaf.state(_world.site)
		now.append(doors.cost(leaf))
		if now != leaf.told:
			leaf.told = now
			_turned.append([id] + now)


## The sandbag walls near the player: a wall stops nobody for ever, so the worker knows what a step over it is worth.
func _look_at_walls(eye: Vector3) -> void:
	var works := _world.module(&"works")
	if works == null or works.pieces.is_empty() and _walls.is_empty():
		return
	for id: int in _walls.keys():
		var p: Object = works.pieces.get(id)
		if p == null or ZombieWalls.top_of(works, p) < ZombieWalls.LOW or p.place.distance_squared_to(eye) > LEAVE * LEAVE:
			_walls.erase(id)
			_fell.append(id)
	for id: int in works.pieces:
		var p: Object = works.pieces[id]
		if p.rows == 0 or absf(p.place.x - eye.x) > RADIUS or absf(p.place.z - eye.z) > RADIUS or ZombieWalls.top_of(works, p) < ZombieWalls.LOW:
			continue
		var row := ZombieWalls.row_of(works, p)
		if _walls.get(id) != row:
			_walls[id] = row
			_built.append(row)


static func shut(leaf: Leaf, site: Site) -> bool:
	var s := leaf.state(site)
	return not s[2] and s[1] == 0.0 and absf(s[0]) < 0.5


# ---------------------------------------------------------------- the ways

## Each frame: `eye` = the own player; `list` = the zombies that this page moves. Their `way` gets new places now and then.
func step(delta: float, eye: Vector3, list: Array[Zombie]) -> void:
	_scan(eye)
	_wait -= delta
	if _busy > 2:
		return
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = EACH
		_look_at_doors(eye)
		_look_at_walls(eye)
	_tell()
	if _wait > 0.0 or _asking or _rounds == 0 or _queue.size() > 0:
		return
	_wait = EACH
	_ways(eye, list)


func _ways(eye: Vector3, list: Array[Zombie]) -> void:
	_asking = true
	var z := []
	var by_id: Dictionary[int, Zombie] = {}
	for zombie in list:
		if zombie.position.distance_to(eye) < RADIUS + 10.0:
			z.append_array([zombie.id, snappedf(zombie.position.x, 0.001), snappedf(zombie.position.y, 0.001), snappedf(zombie.position.z, 0.001)])
			by_id[zombie.id] = zombie
		else:
			zombie.way.clear()
	var answer := (await _ask({"op": "ways", "p": _list(eye), "z": z})).to_float32_array()
	_asking = false
	var i := 0
	while i < answer.size():
		var zombie: Zombie = by_id.get(int(answer[i]))
		var n := int(answer[i + 1])
		if zombie:
			zombie.way = answer.slice(i + 2, i + 2 + 5 * n)
			zombie.way_at = 0
			places += n
		i += 2 + 5 * n


## Forgets all ways (a new game).
func clear() -> void:
	_ask({"op": "clear"})


func _ask(question: Dictionary) -> PackedByteArray:
	_busy += 1
	var bytes := await Files.ask(WORKER, question) if OS.has_feature("web") else await _ask_process(question)
	_busy -= 1
	return bytes


func _ask_process(question: Dictionary) -> PackedByteArray:
	if _pipe.is_empty():
		return PackedByteArray()
	_sent += 1
	var id := _sent
	var raw := JSON.stringify(question).to_utf8_buffer()
	if raw.size() > 32768:                 # more than a pipe takes at once
		var path := OS.get_cache_dir().path_join("kalkune-ways-%d-%d.json" % [OS.get_process_id(), id])
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(raw)
		file.close()
		raw = JSON.stringify({"file": path}).to_utf8_buffer()
	var head := PackedByteArray()
	head.resize(4)
	head.encode_u32(0, raw.size())
	_pipe.stdio.store_buffer(head)
	_pipe.stdio.store_buffer(raw)
	while true:
		var got: Array = await _native
		if got[0] == id:
			return got[1]
	return PackedByteArray()


func _process(_delta: float) -> void:
	if _pipe.is_empty():
		return
	while true:
		var part: PackedByteArray = _pipe.stdio.get_buffer(1 << 20)
		if part.is_empty():
			break
		_have.append_array(part)
	while _have.size() >= 4 and _have.size() >= 4 + _have.decode_u32(0):
		var size := _have.decode_u32(0)
		var bytes := _have.slice(4, 4 + size)
		_have = _have.slice(4 + size)
		_answered += 1
		_native.emit(_answered, bytes)
