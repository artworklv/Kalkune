extends Node
## Doors, hatches and gates in holes. A leaf of a house is cut as the wall round it: the part in the hole does not stop anybody.
## A gate of the garages is whole or gone: a hole that takes a quarter of it or its hinges tears it off (`torn` of garages.js), it
## flies as a body and stays where it lies. Which leaves are gone follows from the holes alone.

const TORN := 0.25
const LEAF_MASS := 45.0
const FLY_S := 10.0
const THROW := 3.0                ## m: a blast throws the leaves that lie this near to the edge of its hole
const CUT := -0.1                 ## a part of a leaf this deep in a hole is gone
const ROWS := 8
const COLUMNS := 4
const LAYER_DEBRIS := 32
const CELL := 8.0

## A gate of the garages is gone from its frame: its number. (`garages`: the light of the day comes in.)
signal gate_torn(index: int)

class Leaf:
	var door: Site.Door
	var body: RigidBody3D
	var time := 0.0
	var speed := 0.0      ## m/s in the last step
	var pose: Transform3D

var _home: Node3D
var _site: Site
var _gates: Dictionary[int, Dictionary] = {}      ## number of the door -> {normal, floor}
var _torn: Dictionary[int, Leaf] = {}
var _cut: Dictionary[int, float] = {}             ## leaves of the houses in holes -> their angle at the last test
var _wait := 0.0
var _near: Dictionary[Vector2i, Array] = {}       ## a cell of the ground -> the numbers of its doors
var _wanted: Dictionary[int, Vector4] = {}        ## the leaves to test -> the blast (zero = none)


func setup(home: Node3D) -> void:
	_home = home
	_site = home.world.site
	for door in _site.doors:
		var key := Vector2i(floori(door.closed.origin.x / CELL), floori(door.closed.origin.z / CELL))
		if not _near.has(key):
			_near[key] = []
		_near[key].append(door.index)
	for g: Dictionary in home.world.meta.gar.gates:
		for i: int in g.d:
			_gates[i] = {"normal": Vector3(g.n[0], 0, g.n[1])}


func torn(index: int) -> bool:
	return _torn.has(index)


## A hole is there. `fresh`: a blast of this moment (the leaves fly).
func hole(at: Vector3, radius: float, fresh: bool) -> void:
	var r := radius + THROW + (12.0 if fresh else 0.0)
	for x in range(floori((at.x - r) / CELL), floori((at.x + r) / CELL) + 1):
		for z in range(floori((at.z - r) / CELL), floori((at.z + r) / CELL) + 1):
			for index: int in _near.get(Vector2i(x, z), []):
				var far := _site.doors[index].closed.origin.distance_to(at)
				if far < radius + 3.0 or (_torn.has(index) and fresh):
					_wanted[index] = Vector4(at.x, at.y, at.z, radius) if fresh else _wanted.get(index, Vector4.ZERO)


## The houses stand again: each leaf that is not whole gets a new test.
func restored() -> void:
	_wanted.clear()
	for index: int in _cut.keys() + _torn.keys():
		_wanted[index] = Vector4.ZERO


func idle() -> bool:
	return _wanted.is_empty()


func _process(_delta: float) -> void:
	var began := Time.get_ticks_usec()
	for index: int in _wanted.keys():
		var blast := _wanted[index]
		_wanted.erase(index)
		if _gates.has(index):
			_test_gate(_site.doors[index], blast)
		else:
			_test_leaf(_site.doors[index])
		if Time.get_ticks_usec() - began > 1000:
			return


func _test_leaf(door: Site.Door) -> void:
	var pose := door.pose()
	var keep: Array[AABB] = []
	var part := door.box.size / Vector3(COLUMNS, ROWS if not door.hatch else 1, 1 if not door.hatch else ROWS)
	for i in COLUMNS:
		for j in ROWS:
			var corner := door.box.position + part * (Vector3(i, j, 0) if not door.hatch else Vector3(i, 0, j))
			if _home.sdf(pose * (corner + part / 2.0)) >= CUT:
				keep.append(AABB(corner, part))
	var whole := keep.size() == COLUMNS * ROWS
	if whole and not _cut.has(door.index):
		return
	for node in door.body.get_children():
		if node is CollisionShape3D:
			node.queue_free()
	for box: AABB in [door.box] if whole else keep:
		var shape := BoxShape3D.new()
		shape.size = box.size.max(Vector3.ONE * 0.02)
		var node := CollisionShape3D.new()
		node.shape = shape
		node.position = box.get_center()
		door.body.add_child(node)
	if whole:
		_cut.erase(door.index)
	else:
		_cut[door.index] = door.angle


func _test_gate(door: Site.Door, blast: Vector4) -> void:
	var at := Vector3(blast.x, blast.y, blast.z)
	if _torn.has(door.index):
		var leaf := _torn[door.index]
		if blast.w > 0.0:
			if (leaf.pose * door.box.get_center()).distance_to(at) < blast.w + THROW:
				_fly(leaf, blast)
		elif not _is_torn(door):
			if leaf.body:
				leaf.body.queue_free()
			_torn.erase(door.index)
			_site.show_leaf(door.index, true)
		return
	if not _is_torn(door):
		return
	var leaf := Leaf.new()
	leaf.door = door
	leaf.pose = door.pose()
	_torn[door.index] = leaf
	_site.show_leaf(door.index, false)
	_reach_far(door)
	if blast.w > 0.0:
		_fly(leaf, blast)
		var audio: Node = _home.world.module(&"audio")
		if audio:
			audio.play("car_crash", leaf.pose * door.box.get_center(), 0.35)
	else:
		_lay(leaf)
	gate_torn.emit(door.index)


# 4 x 4 points of the leaf in the closed and in the open gate, and the wall behind its hinges: the server does not send the
# angle at the blast, so both places count
func _is_torn(door: Site.Door) -> bool:
	var box := door.box
	if not door.hatch:
		var side := signf(box.position.x + box.end.x) * -0.15
		for y: float in [0.28, box.size.y - 0.28]:
			if _home.sdf(door.closed * Vector3(side, box.position.y + y, 0)) < 0.0:
				return true
	for angle: float in [0.0, door.open_angle]:
		var pose := Transform3D(Basis(door.axis, angle) * door.closed.basis, door.closed.origin)
		var n := 0
		for i in 4:
			for j in 4:
				var p := Vector3(box.position.x + box.size.x * (i + 0.5) / 4.0, box.position.y + box.size.y * (j + 0.5) / 4.0, box.get_center().z)
				if _home.sdf(pose * p) < 0.0:
					n += 1
		if n >= TORN * 16.0:
			return true
	return false


# out of the gate more than into the box
func _fly(leaf: Leaf, blast: Vector4) -> void:
	var box := leaf.door.box
	var middle := leaf.pose * box.get_center()
	var way := middle - Vector3(blast.x, blast.y, blast.z)
	var speed := minf(12.0, 5.0 * sqrt(blast.w)) / (1.0 + 0.25 * maxf(0.0, way.length() - blast.w))
	way = way.normalized() + 0.5 * (_gates[leaf.door.index].normal as Vector3)
	way.y = maxf(way.y, 0.0) + 0.35
	if leaf.body:
		leaf.body.queue_free()
	var body := RigidBody3D.new()
	body.collision_layer = LAYER_DEBRIS
	body.collision_mask = Site.LAYER_WORLD | LAYER_DEBRIS | Chassis.LAYER_SHELL
	body.mass = LEAF_MASS
	body.continuous_cd = true
	body.linear_damp = 0.1
	body.angular_damp = 0.5
	var shape := BoxShape3D.new()
	# a little smaller than the leaf: it does not stick between the jambs
	shape.size = Vector3(box.size.x * 0.94, box.size.y * 0.94, 0.06)
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
	add_child(body)
	body.global_transform = Transform3D(leaf.pose.basis, middle)
	body.linear_velocity = way.normalized() * speed * randf_range(0.8, 1.2)
	body.angular_velocity = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * speed
	leaf.body = body
	leaf.speed = body.linear_velocity.length()
	leaf.time = 0.0


# flat in front of its gate, for a player who came after the blast
func _lay(leaf: Leaf) -> void:
	var box := leaf.door.box
	var n: Vector3 = _gates[leaf.door.index].normal
	var random := RandomNumberGenerator.new()
	random.seed = leaf.door.index + 1
	var middle := leaf.door.closed * box.get_center() + n * (1.6 + 1.2 * random.randf()) + Vector3(-n.z, 0, n.x) * (random.randf() - 0.5) * 0.8
	middle.y = _home.surface(middle.x, middle.z) + box.size.z / 2.0 + 0.01
	# its top falls outward: a turn about the front of the row
	var turn := Basis(Vector3.UP, (random.randf() - 0.5) * 0.9) * Basis(Vector3(n.z, 0, -n.x).normalized(), PI / 2.0) * leaf.door.closed.basis
	leaf.pose = Transform3D(turn, middle - turn * box.get_center())
	_site.place_leaf(leaf.door.index, leaf.pose)


# the mesh with the leaves of its row shows also when a leaf lies far from it
func _reach_far(door: Site.Door) -> void:
	for node in _site.get_children():
		if node is MeshInstance3D and node.name.begins_with("D%d_" % door.house):
			(node as MeshInstance3D).extra_cull_margin = 20.0


func _physics_process(delta: float) -> void:
	for leaf: Leaf in _torn.values():
		if leaf.body == null:
			continue
		leaf.time += delta
		# it hits the ground or a wall
		var speed := leaf.body.linear_velocity.length()
		if leaf.speed - speed > 2.5:
			var audio: Node = _home.world.module(&"audio")
			if audio:
				audio.play("hit_metal", leaf.body.global_position, minf(1.0, (leaf.speed - speed) / 6.0))
		leaf.speed = speed
		var basis := leaf.body.global_basis
		leaf.pose = Transform3D(basis, leaf.body.global_position - basis * leaf.door.box.get_center())
		_site.place_leaf(leaf.door.index, leaf.pose)
		if leaf.body.sleeping or leaf.time > FLY_S or leaf.pose.origin.y < -60.0:
			leaf.body.queue_free()
			leaf.body = null
	# a leaf that turns goes into the hole or out of it
	_wait += delta
	if _wait < 0.2:
		return
	_wait = 0.0
	for index: int in _cut.keys():
		if absf(_site.doors[index].angle - _cut[index]) > 0.02:
			_test_leaf(_site.doors[index])
