class_name SquadStore
extends Node3D
## What a squad builds with (#134), at one strongpoint: the cart with its sacks, the crate for the rounds, the sacks in the hands of its people
## and those that fell. Two draw calls with the meshes and the materials of the walls: no new program for the graphics card.

const CART := Vector3(1.45, 0, 1.1)        ## from the crate of the server, where a worker takes a sack: x to the free side, z to the back
const CRATE := Vector3(1.15, 0, 0.1)
const BED := 0.46                  ## m: the floor of the cart
const LIES := 30.0                 ## s that a sack lies which somebody dropped
const BOX := AABB(Vector3(-16, -3, -16), Vector3(32, 6, 32))      ## the people of a squad stay within 12 m

static var _wood: ArrayMesh

var point: Squads.Point
var hands: Array[Transform3D] = []         ## in the world; of this frame

var _sacks := MultiMeshInstance3D.new()
var _still := PackedFloat32Array()         ## the instances on the cart and on the ground
var _fallen: Array[Array] = []             ## [Transform3D, ms: it goes]
var _shown := -1


func _init(at: Squads.Point) -> void:
	point = at
	position = at.crate
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## `sacks` = the models of the module `works`.
func build(world: World, sacks: Sacks) -> void:
	for spot: Array in [[CART, 0.12], [CRATE, -0.1]]:
		var at := _ground(world, point.at(spot[0].x, spot[0].z))
		var node := _many(_mesh() if spot[0] == CART else _box_mesh())
		node.multimesh.instance_count = 1
		node.multimesh.buffer = WorksHeap.instance(Transform3D(Basis(Vector3.UP, point.yaw + spot[1] * point.side), at - position), Color(0, 0, 0, 0))
		if spot[0] == CART:
			_load_cart(Transform3D(Basis(Vector3.UP, point.yaw + spot[1] * point.side), at))
	_sacks.multimesh = MultiMesh.new()
	_dress(_sacks, sacks.sack(WorksLayout.FLAT, 1))
	_draw()


static func _ground(world: World, at: Vector3) -> Vector3:
	var hit := world.ray(at + Vector3.UP * 2.0, at + Vector3.DOWN * 3.0, Site.LAYER_WORLD)
	return hit.position if hit else at


func _many(mesh: Mesh) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	_dress(node, mesh)
	return node


func _dress(node: MultiMeshInstance3D, mesh: Mesh) -> void:
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	node.multimesh.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = BOX
	add_child(node)


## 12 sacks in 3 layers.
func _load_cart(cart: Transform3D) -> void:
	for i in 12:
		var layer := i / 4
		var turned := Basis(Vector3.UP, (0.06 if i % 3 else -0.08) + (PI if i % 2 else 0.0))
		var at := Vector3(0.28 * (1.0 if i % 2 else -1.0), BED + 0.02 + WorksLayout.ROW * layer, 0.17 * (1.0 if i / 2 % 2 else -1.0))
		_still.append_array(_instance(cart * Transform3D(turned, at), 0.13 * (i % 5) - 0.2))


func _instance(pose: Transform3D, tone: float) -> PackedFloat32Array:
	pose.origin -= position
	return WorksHeap.instance(pose, Color(tone, 0.1, 0.4, 0.2))


## Somebody lets a sack fall: the wall does not get it.
func drop(world: World, at: Vector3, yaw: float) -> void:
	_fallen.append([Transform3D(Basis(Vector3.UP, yaw + 0.4), _ground(world, at)), Time.get_ticks_msec() + int(LIES * 1000.0)])
	_shown = -1


func fallen() -> int:
	return _fallen.size()


## `hands` are new.
func step() -> void:
	while _fallen and _fallen[0][1] < Time.get_ticks_msec():
		_fallen.pop_front()
		_shown = -1
	if hands or _shown != 0:
		_draw()


func _draw() -> void:
	var all := _still.duplicate()
	for f in _fallen:
		all.append_array(_instance(f[0], -0.3))
	for pose in hands:
		all.append_array(_instance(pose, 0.2))
	var n := all.size() / 16
	if _sacks.multimesh.instance_count != n:
		_sacks.multimesh.instance_count = n
	_sacks.multimesh.buffer = all
	_shown = hands.size()


# ---------------------------------------------------------------- the wood

static func _plank(tool: SurfaceTool, at: Vector3, size: Vector3, turned := Basis.IDENTITY) -> void:
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = side
			var v := n.cross(u)
			var half := size / 2.0
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				tool.add_vertex(at + turned * ((n + u * c.x + v * c.y) * half))


static func _finish(tool: SurfaceTool) -> ArrayMesh:
	tool.generate_normals()
	var out := tool.commit()
	out.surface_set_material(0, WorksHeap.rope_material())
	return out


## A hand cart: its bed, two wheels, two handles.
static func _mesh() -> ArrayMesh:
	if _wood:
		return _wood
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		_plank(tool, Vector3(0, BED - 0.015, -0.32 + 0.16 * i), Vector3(1.2, 0.03, 0.15))
	for x: float in [-0.5, 0.0, 0.5]:
		_plank(tool, Vector3(x, BED - 0.06, 0), Vector3(0.07, 0.06, 0.8))
	for z: float in [-0.39, 0.39]:
		_plank(tool, Vector3(0.35, BED - 0.06, z), Vector3(1.9, 0.05, 0.05))      # the handles are the ends of the frame
		_plank(tool, Vector3(0, BED + 0.09, z), Vector3(1.2, 0.09, 0.025))
		_plank(tool, Vector3(0.55, BED / 2.0 - 0.04, z * 0.9), Vector3(0.05, BED - 0.08, 0.05))
		for i in 12:                    # a wheel
			var a := TAU * i / 12.0
			_plank(tool, Vector3(-0.2 + 0.3 * cos(a), 0.31 + 0.3 * sin(a), z * 1.18), Vector3(0.05, 0.165, 0.05), Basis(Vector3.BACK, a))
			if i % 3 == 0:
				_plank(tool, Vector3(-0.2 + 0.15 * cos(a), 0.31 + 0.15 * sin(a), z * 1.18), Vector3(0.3, 0.035, 0.03), Basis(Vector3.BACK, a))
	_plank(tool, Vector3(-0.2, 0.31, 0), Vector3(0.05, 0.05, 0.98))
	_wood = _finish(tool)
	return _wood


static var _case: ArrayMesh

## The crate for the rounds, with its lid ajar.
static func _box_mesh() -> ArrayMesh:
	if _case:
		return _case
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		for z: float in [-0.2, 0.2]:
			_plank(tool, Vector3(0, 0.07 + 0.125 * i, z), Vector3(0.78, 0.115, 0.022))
		for x: float in [-0.38, 0.38]:
			_plank(tool, Vector3(x, 0.07 + 0.125 * i, 0), Vector3(0.022, 0.115, 0.38))
	for x: float in [-0.28, 0.28]:
		for z: float in [-0.222, 0.222]:
			_plank(tool, Vector3(x, 0.19, z), Vector3(0.06, 0.38, 0.022))
	_plank(tool, Vector3(0, 0.02, 0), Vector3(0.76, 0.03, 0.38))
	_plank(tool, Vector3(0, 0.27, 0), Vector3(0.74, 0.02, 0.36))      # the full belts
	_plank(tool, Vector3(0, 0.52, -0.3), Vector3(0.8, 0.025, 0.42), Basis(Vector3.RIGHT, -1.15))
	_case = _finish(tool)
	return _case
