class_name WayFinder
extends Node
## The ways to the own player, from a worker (web/src/ways/index.js; headless Godot runs it as a process of Bun). It gets the
## triangles of the solid bodies round the player, piece by piece, and what changes there: a hole, a crater, a tile, a door.

const RADIUS := 62.0             ## m round the player: the search ends at 55 m of way
const LEAVE := 90.0              ## m: farther away a body leaves the memory of the worker
const PIECE := 6000              ## corners of one message: a frame with 27 000 was 13 ms longer
const SCAN := 0.002              ## s of a frame for the look at the bodies, at most
const REST_SCAN := 0.0003        ## s of a frame without a zombie for the boxes of the bodies: the town needs 0.3 s for all
const ROUND := 30                ## frames for a look at the near ones, and for one at all new ones after the first join
const SLOW_ROUND := 600          ## … and for one at all of them: a far one can get another shape
const REACH := RADIUS + MARGIN
const SQUARES := 4               ## squares round him that get a look in one frame
const CELL := 32.0               ## m of a square of `_cells`
const WIDE := 64                 ## a body on more squares is in `_wide`
const MARGIN := 20.0             ## m more than RADIUS: such a body is a near one
const MOVED := 10.0              ## m that he goes before the next look at the squares round him: 12 000 bodies stand in the town that is loaded
const DOORS := 15.0              ## m that he goes before the doors round him are collected again
const DOOR_CELL := 2.0
const STEP_REACH := 2.0          ## m: a longer way than this asks the physics for the doors on it
const EACH := 0.15               ## s between two questions for the ways
const WORKER := "waysWorker.js"

## A door leaf of the site or of a house of the territory.
class Leaf:
	var id: int
	var index := -1               ## of `Site.doors`
	var town: Object = null       ## a door of the module territory
	var middle: Vector3
	var told := []
	var key := 0                  ## in `ZombieDoors.all`
	var base := -1.0              ## what it costs while nobody works at it: that never changes
	var row := []                 ## what the worker gets of it once

	## Its angle, that to which it turns, it is gone.
	func state(site: Site) -> Array:
		if town:
			return [town.angle, town.target, town.broken]
		var d := site.doors[index]
		return [d.angle, d.target, d.gone]

	## It is as the worker knows it. Two hundred of them are near in the town, so no new list for each.
	func stands(site: Site) -> bool:
		if town:
			return told[0] == town.angle and told[1] == town.target and told[2] == town.broken
		var d := site.doors[index]
		return told[0] == d.angle and told[1] == d.target and told[2] == d.gone

class Solid:
	var id: int
	var at: int                   ## its place in `_solids`, −1 = it is gone
	var squares := Rect2i()       ## of `_cells`, without a size = none
	var near := -1                ## … and in `_near`
	var node: CollisionShape3D
	var shape: Shape3D
	var low: Vector3              ## its box in the world …
	var high: Vector3
	var pieces := 0               ## that the worker has
	var known := false            ## the box is there
	var waits := false            ## it is in `_queue`

var leaves: Dictionary[int, Leaf] = {}
var doors: ZombieDoors            ## what a shut leaf costs
var places := 0                   ## for the tests: ways that came

var _world: World
var _solids: Array[Solid] = []
var _near: Array[Solid] = []
var _of_node: Dictionary[int, Solid] = {}
var _leaf_of: Dictionary[int, int] = {}      ## the shape of a door -> its leaf
var _dropped: Array[String] = []
var _queue: Array[Solid] = []
var _next := 0
var _at := 0                      ## the solid that the slow look at all of them comes to
var _fresh: Array[Solid] = []     ## nobody measured them yet
var _cells: Dictionary[Vector2i, Array] = {}      ## square of CELL m -> the solids whose box touches it
var _wide: Array[Solid] = []
var _due: Array[Array] = []       ## the lists of the squares round him that still need a look
var _near_at := 0
var _rounds := 0
var _from := Vector3.INF         ## where he was at the last look at the squares
var _by: Array = []              ## the ids of the leaves within RADIUS + DOORS of `_by_at`
var _by_at := Vector3.INF
var _door_squares: Dictionary[Vector2i, bool] = {}      ## squares of DOOR_CELL m with a leaf of `_by` in reach of a step
var _by_of := 0                  ## leaves when they were collected
var _look_in := 0.0
var _wait := 0.0
var _asking := false
var _busy := 0                    ## messages without an answer
var _helper: Helper              ## without a page
var _doors: Dictionary[int, Array] = {}      ## the leaves that the worker does not know yet
var _turned: Array = []           ## … and those that moved
var _away: Array[int] = []        ## … and those whose tile went away
var _walls: Dictionary[int, Array] = {}      ## the sandbag walls that the worker knows, as ZombieWalls.row_of
var _built: Array = []            ## … those that are new or worn
var _fell: Array[int] = []        ## … and those that are gone


func setup(world: World) -> void:
	_world = world
	_collect(world)
	get_tree().node_added.connect(_on_added)
	get_tree().node_removed.connect(_on_removed)
	if not OS.has_feature("web"):
		_helper = Helper.new("web/src/ways/native.js", [], "ways")
		_helper.again.connect(_tell_again)


## The process is new and knows nothing (Helper): it gets all that is near once more. No way comes before the next look at all bodies.
func _tell_again() -> void:
	for s in _solids:
		s.pieces = 0
		s.waits = false
	for list: Array in [_queue, _dropped, _turned, _away, _built, _fell]:
		list.clear()
	_walls.clear()
	_doors.clear()
	for id in leaves:
		leaves[id].told = []
		_doors[id] = leaves[id].row
	_fresh = _solids.duplicate()
	_from = Vector3.INF
	_rounds = 0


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
	_fresh.append(s)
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
		_leave(s)
		_lift(s)
		# at once: without zombies there is no scan, and the list would grow with each tile
		var end: Solid = _solids.pop_back()
		if end != s:
			_solids[s.at] = end
			end.at = s.at
		s.at = -1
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
	leaf.row = [leaf.id, [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z], _list(pose.origin), _list(box.position), _list(box.end)]
	_doors[leaf.id] = leaf.row


static func _list(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _forget(s: Solid) -> void:
	for i in s.pieces:
		_dropped.append("%d:%d" % [s.id, i])
	s.pieces = 0
	if s.waits:
		s.waits = false
		_queue.erase(s)


## A box and a round thing of 1 m. The triangles of a new mesh are a question to the graphics card, and the page waited 70 ms for the answer in a
## fight, for each few boxes that came near: these are asked once, and all others are the same ones, only larger.
static var _unit_box: PackedVector3Array
static var _unit_round: PackedVector3Array


static func _faces(s: Solid) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var to := s.node.global_transform
	if s.shape is ConcavePolygonShape3D:
		faces = s.shape.get_faces()
	elif s.shape is BoxShape3D:
		if _unit_box.is_empty():
			_unit_box = BoxMesh.new().get_faces()
		faces = Transform3D(Basis.from_scale(s.shape.size), Vector3.ZERO) * _unit_box
	elif s.shape is CylinderShape3D or s.shape is CapsuleShape3D:
		if _unit_round.is_empty():
			var mesh := CylinderMesh.new()
			mesh.top_radius = 1.0
			mesh.bottom_radius = 1.0
			mesh.height = 1.0
			mesh.radial_segments = 8
			mesh.rings = 0
			_unit_round = mesh.get_faces()
		faces = Transform3D(Basis.from_scale(Vector3(s.shape.radius, s.shape.height, s.shape.radius)), Vector3.ZERO) * _unit_round
	elif s.shape is ConvexPolygonShape3D:
		var kept: Array = s.shape.get_meta(&"faces", [])      # a vehicle changes the points of its hull
		if kept.is_empty() or kept[0] != s.shape.points:
			kept = [s.shape.points, s.shape.get_debug_mesh().get_faces()]
			s.shape.set_meta(&"faces", kept)
		faces = kept[1]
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


## Each frame without a zombie: measures the new bodies. Else the first zombie starts it for the whole town, 2 ms of each frame, and no zombie
## has a way before the end.
func rest() -> void:
	var until := Time.get_ticks_usec() + int(REST_SCAN * 1e6)
	while _fresh and Time.get_ticks_usec() < until:
		_measure(_fresh.pop_back())


func _measure(s: Solid) -> void:
	if s.at < 0:
		return
	s.shape = s.node.shape
	s.known = true
	var box := _box(_faces(s)) if s.shape else AABB()
	s.low = box.position
	s.high = box.end
	_lay(s)
	if s.shape == null:
		_keep(s)              # it gets one later


## Looks at some of the bodies: new ones, those that changed, those that came near or are far now. The way of the player leads over squares, and
## only the bodies on those near him get a look: in a drive the look at all 12 000 took 2 ms of each frame.
func _scan(eye: Vector3) -> void:
	var until := Time.get_ticks_usec() + int(SCAN * 1e6)
	var most := _fresh.size() if _rounds == 0 else _solids.size() / ROUND + 1
	while _fresh and most > 0 and Time.get_ticks_usec() < until:
		most -= 1
		var s: Solid = _fresh.pop_back()
		if s.at >= 0:
			_look(s, eye)
	if eye.distance_squared_to(_from) > MOVED * MOVED:
		_from = eye
		_due = _round(eye)
	most = SQUARES
	while _due and most > 0:
		most -= 1
		for s: Solid in _due.pop_back():
			if s.near < 0 and s.low.x - eye.x < REACH and eye.x - s.high.x < REACH and s.low.z - eye.z < REACH and eye.z - s.high.z < REACH:
				_look(s, eye)
	if _fresh.is_empty() and _due.is_empty() and _rounds == 0:
		_rounds = 1
	most = mini(_solids.size(), _solids.size() / SLOW_ROUND + 1)
	while most > 0:
		most -= 1
		_at = (_at + 1) % _solids.size()
		if _solids[_at].known:
			_look(_solids[_at], eye)
	most = _near.size() / ROUND + 1
	while _near and most > 0 and Time.get_ticks_usec() < until:
		most -= 1
		_near_at = _near_at % _near.size()
		var s := _near[_near_at]
		_look(s, eye)
		if s.near >= 0:                 # else the last one of the list is at its place now, and it is the next one
			_near_at += 1


## The bodies on the squares round him, by square.
func _round(eye: Vector3) -> Array[Array]:
	var lists: Array[Array] = [_wide]
	for x in range(floori((eye.x - REACH) / CELL), floori((eye.x + REACH) / CELL) + 1):
		for z in range(floori((eye.z - REACH) / CELL), floori((eye.z + REACH) / CELL) + 1):
			if _cells.has(Vector2i(x, z)):
				lists.append(_cells[Vector2i(x, z)])
	return lists


## Its box is new: puts it on its squares.
func _lay(s: Solid) -> void:
	_lift(s)
	var from := Vector2i(floori(s.low.x / CELL), floori(s.low.z / CELL))
	s.squares = Rect2i(from, Vector2i(floori(s.high.x / CELL), floori(s.high.z / CELL)) - from + Vector2i.ONE)
	if s.squares.get_area() > WIDE:
		_wide.append(s)
		return
	for x in range(s.squares.position.x, s.squares.end.x):
		for z in range(s.squares.position.y, s.squares.end.y):
			_cells.get_or_add(Vector2i(x, z), []).append(s)


func _lift(s: Solid) -> void:
	if s.squares.get_area() > WIDE:
		_wide.erase(s)
	else:
		for x in range(s.squares.position.x, s.squares.end.x):
			for z in range(s.squares.position.y, s.squares.end.y):
				var list: Array = _cells[Vector2i(x, z)]
				list.erase(s)
				if list.is_empty():
					_cells.erase(Vector2i(x, z))
	s.squares = Rect2i()


func _look(s: Solid, eye: Vector3) -> void:
	var on: bool = not s.node.disabled and s.node.get_parent().collision_layer & Site.LAYER_WORLD != 0
	if s.node.shape != s.shape or not s.known:
		_forget(s)
		_measure(s)
	var d := Vector2(maxf(maxf(s.low.x - eye.x, eye.x - s.high.x), 0.0), maxf(maxf(s.low.z - eye.z, eye.z - s.high.z), 0.0)).length()
	if s.pieces and (not on or d > LEAVE):
		_forget(s)
	elif on and s.shape and s.pieces == 0 and d < RADIUS and not s.waits:
		s.waits = true
		_queue.append(s)
	if d < RADIUS + MARGIN or s.pieces or s.shape == null:
		_keep(s)
	else:
		_leave(s)


func _keep(s: Solid) -> void:
	if s.near < 0:
		s.near = _near.size()
		_near.append(s)


func _leave(s: Solid) -> void:
	if s.near < 0:
		return
	var end: Solid = _near.pop_back()
	if end != s:
		_near[s.near] = end
		end.near = s.near
	s.near = -1


## One message with what is new.
func _tell() -> void:
	var add := []
	var size := 0
	while _queue and size < PIECE:
		var s: Solid = _queue.pop_front()
		s.waits = false
		if s.near < 0:                  # he drove on: it is far now
			continue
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
	_door_squares.clear()
	for id in leaves:
		var middle := leaves[id].middle
		if absf(middle.x - eye.x) < RADIUS + DOORS and absf(middle.z - eye.z) < RADIUS + DOORS:
			_by.append(id)
			_mark_door(leaves[id])


## Its squares: half open a leaf reaches as far as it is wide.
func _mark_door(leaf: Leaf) -> void:
	var far: float = STEP_REACH + maxf(leaf.row[4][0] - leaf.row[3][0], leaf.row[4][2] - leaf.row[3][2])
	for x in range(floori((leaf.middle.x - far) / DOOR_CELL), floori((leaf.middle.x + far) / DOOR_CELL) + 1):
		for z in range(floori((leaf.middle.z - far) / DOOR_CELL), floori((leaf.middle.z + far) / DOOR_CELL) + 1):
			_door_squares[Vector2i(x, z)] = true


## No leaf is on a way of at most STEP_REACH m from `at`, as far as this knows.
func no_door_near(at: Vector3) -> bool:
	return _by_of == leaves.size() and absf(at.x - _by_at.x) < RADIUS and absf(at.z - _by_at.z) < RADIUS and not _door_squares.has(Vector2i(floori(at.x / DOOR_CELL), floori(at.z / DOOR_CELL)))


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
		if leaf.base < 0.0:
			leaf.key = ZombieDoors.key_of(leaf)
			leaf.base = doors.cost_of(leaf, null)
		var worked: ZombieDoors.Breach = doors.all.get(leaf.key)
		var cost := doors.cost_of(leaf, worked) if worked else leaf.base
		if leaf.told.size() == 4 and leaf.told[3] == cost and leaf.stands(_world.site):
			continue
		var now := leaf.state(_world.site)
		now.append(cost)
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
	var bytes := await _helper.ask(question) if _helper else await Files.ask(WORKER, question)
	_busy -= 1
	return bytes
