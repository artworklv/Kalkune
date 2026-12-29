class_name FxMarks
extends Node3D
## What a shot or a blast leaves on a surface: bullet holes and stains (one MultiMesh), and the pits, cut from the triangles
## of the wall, so they go round an edge and never hang in the air. The soot is in soot.gd.

const HOLES := 2048
const ON_THINGS := 16         ## holes on one leaf of a door or one car
const THINGS_TOTAL := 64
const STAMPS := 40
const LIFT := 0.004
const SWEEP := 128            ## holes that a frame looks at after a change of the walls
const ZERO := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)

var world: World
var count := 0

var _material: ShaderMaterial
var _pit_material: ShaderMaterial
var _all: MultiMeshInstance3D
var _at := PackedVector3Array()
var _live := PackedByteArray()
var _next := 0
var _sweep := 0
var _ring: Array[Dictionary] = []        ## holes on moving things, the oldest first: {node, slot}
var _stamps: Array[Dictionary] = []      ## the pits: {node, at, size}


func _init(game: World, decals: Texture2D, decals_n: Texture2D, pits: Texture2D, pits_n: Texture2D) -> void:
	world = game
	_material = _make(decals, decals_n, true, 1.0, 0.85)
	_pit_material = _make(pits, pits_n, false, 1.3, 0.92)
	_pit_material.set_meta("grid", 2)
	_all = _holes(HOLES)
	add_child(_all)
	_at.resize(HOLES)
	_live.resize(HOLES)


func _make(map: Texture2D, normals: Texture2D, tiled: bool, deep: float, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://fx/mark.gdshader")
	m.set_shader_parameter("albedo_map", map)
	m.set_shader_parameter("normal_map", normals)
	m.set_shader_parameter("tiled", tiled)
	m.set_shader_parameter("depth_scale", deep)
	m.set_shader_parameter("rough", rough)
	m.render_priority = 1
	return m


func _holes(capacity: int) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _material
	var out := MultiMeshInstance3D.new()
	out.multimesh = MultiMesh.new()
	out.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	out.multimesh.use_custom_data = true
	out.multimesh.mesh = quad
	out.multimesh.instance_count = capacity
	out.multimesh.visible_instance_count = 0
	if capacity == HOLES:
		out.multimesh.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	else:
		out.multimesh.custom_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


## The place of a mark at `p` on the plane with the normal `n`, 3 mm before it. With `along` its x axis lies along it,
## `stretch` times longer; else it is turned at random.
static func pose(p: Vector3, n: Vector3, size: float, along := Vector3.ZERO, stretch := 1.0) -> Transform3D:
	var x := along - n * along.dot(n)
	if x.length_squared() < 1e-8:
		x = n.cross(Vector3.RIGHT if absf(n.y) > 0.9 else Vector3.UP).normalized().rotated(n, randf() * TAU)
	x = x.normalized()
	var s := size * randf_range(0.8, 1.2)
	return Transform3D(x * s * stretch, n.cross(x) * s, n * s, p + n * 0.003)


## A mark of tile `tile`. `thing`: the leaf of a door or a car that it moves with.
func add(p: Vector3, n: Vector3, tile: int, size: float, along := Vector3.ZERO, stretch := 1.0, thing: Node3D = null) -> void:
	var at := pose(p, n, size, along, stretch)
	if thing:
		_add_on(thing, at, tile)
		return
	var i := _next
	_next = (_next + 1) % HOLES
	var m := _all.multimesh
	m.set_instance_transform(i, at)
	m.set_instance_custom_data(i, Color(tile, 0, 0, 0))
	m.visible_instance_count = maxi(m.visible_instance_count, i + 1)
	_at[i] = p
	count += 1 - _live[i]
	_live[i] = 1


func _add_on(thing: Node3D, at: Transform3D, tile: int) -> void:
	var node: MultiMeshInstance3D = thing.get_node_or_null(^"Holes")
	if node == null:
		node = _holes(ON_THINGS)
		node.name = "Holes"
		thing.add_child(node)
		node.multimesh.visible_instance_count = ON_THINGS
		for i in ON_THINGS:
			node.multimesh.set_instance_transform(i, ZERO)
	_ring = _ring.filter(func(e: Dictionary) -> bool: return is_instance_valid(e.node))
	var taken := _ring.filter(func(e: Dictionary) -> bool: return e.node == node)
	if taken.size() >= ON_THINGS:
		_drop(taken[0])
	elif _ring.size() >= THINGS_TOTAL:
		_drop(_ring[0])
	var used := _ring.filter(func(e: Dictionary) -> bool: return e.node == node).map(func(e: Dictionary) -> int: return e.slot)
	var slot := 0
	while slot in used:
		slot += 1
	node.multimesh.set_instance_transform(slot, thing.global_transform.affine_inverse() * at)
	node.multimesh.set_instance_custom_data(slot, Color(tile, 0, 0, 0))
	_ring.append({"node": node, "slot": slot})


func _drop(e: Dictionary) -> void:
	e.node.multimesh.set_instance_transform(e.slot, ZERO)
	_ring.erase(e)


func _kill(i: int) -> void:
	if _live[i]:
		_live[i] = 0
		count -= 1
		_all.multimesh.set_instance_transform(i, ZERO)


## The marks at the places for which `gone.call(place)` is true go away: a fence that falls.
func wipe(gone: Callable) -> void:
	for i in _all.multimesh.visible_instance_count:
		if _live[i] and gone.call(_at[i]):
			_kill(i)


## The walls changed: the marks in a hole go, some in each frame, and the pits that a hole touches.
func recheck(..._what: Array) -> void:
	_sweep = _all.multimesh.visible_instance_count
	var destruction := world.module(&"destruction")
	for e in _stamps.duplicate():
		if destruction.sdf(e.at) < 0.7 * e.size:
			e.node.queue_free()
			_stamps.erase(e)


func step() -> void:
	if _sweep <= 0:
		return
	var destruction := world.module(&"destruction")
	for i in range(_sweep - 1, maxi(-1, _sweep - 1 - SWEEP), -1):
		if _live[i] and destruction.in_hole(_at[i]):
			_kill(i)
	_sweep -= SWEEP


func clear() -> void:
	for i in _all.multimesh.visible_instance_count:
		_kill(i)
	_all.multimesh.visible_instance_count = 0
	_next = 0
	while _ring:
		if is_instance_valid(_ring[0].node):
			_drop(_ring[0])
		else:
			_ring.pop_front()
	for e in _stamps:
		e.node.queue_free()
	_stamps.clear()


## A pit (tile 0 plaster, 1 brick, 2 wood, 3 metal) with the half width `size` on the wall at `p`.
func pit(p: Vector3, n: Vector3, tile: int, size: float) -> void:
	_stamp(p, n, size, _pit_material, Rect2(tile % 2 * 0.5, tile / 2 * 0.5, 0.5, 0.5), 0.0 if tile == 2 else randf() * TAU)


## One hole and one pit of 1 mm at `at` for some frames (Fx.warm).
func warm(at: Vector3) -> void:
	add(at, Vector3.UP, 0, 0.001)
	var i := posmod(_next - 1, HOLES)
	var nodes: Array[Node] = []
	for place in Shaders.places(world.player.camera):
		for material: ShaderMaterial in [_pit_material, flat_material()]:
			var node := single(QuadMesh.new(), material)
			node.scale = Vector3.ONE * 0.001
			node.position = place
			add_child(node)
			nodes.append(node)
	await Shaders.settle(get_tree())      # not a time: while the driver works, the view draws nothing
	_kill(i)
	for node in nodes:
		node.queue_free()


func _stamp(p: Vector3, n: Vector3, size: float, material: ShaderMaterial, tile: Rect2, turn: float) -> void:
	var u := n.cross(Vector3.RIGHT if absf(n.y) > 0.9 else Vector3.UP).normalized().rotated(n, turn)
	var frame := Transform3D(u * size, n.cross(u) * size, n * size * 0.7, p)
	var destruction := world.module(&"destruction")
	var faces: PackedVector3Array = await destruction.faces_near(p, size * 1.5) if destruction else _faces(frame)
	if not is_inside_tree():
		return
	var mesh := cut(faces, frame, tile)
	if mesh == null:
		return
	var node := single(mesh, material)
	add_child(node)
	_stamps.append({"node": node, "at": p, "size": size})
	if _stamps.size() > STAMPS:
		_stamps.pop_front().node.queue_free()


## A mark with its own mesh as a MultiMesh of one: the holes are a MultiMesh, and the other way to draw is a render pipeline more.
static func single(mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var out := MultiMeshInstance3D.new()
	out.multimesh = MultiMesh.new()
	out.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	out.multimesh.use_custom_data = true
	out.multimesh.mesh = mesh
	out.multimesh.instance_count = 1
	out.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	out.material_override = material
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out


var _flat_material: ShaderMaterial
## The atlas of the holes on a mesh with its own uv: the soot.
func flat_material() -> ShaderMaterial:
	if _flat_material == null:
		_flat_material = _material.duplicate()
		_flat_material.set_shader_parameter("tiled", false)
	return _flat_material


## Without the module `destruction`: the surface before the square, by rays.
func _faces(frame: Transform3D) -> PackedVector3Array:
	const N := 9
	var hits: Array[Dictionary] = []
	var way := -frame.basis.z.normalized()
	for j in N:
		for i in N:
			var from := frame * Vector3(2.0 * i / (N - 1) - 1.0, 2.0 * j / (N - 1) - 1.0, 0.9)
			hits.append(world.ray(from, from + way * frame.basis.z.length() * 1.8, Site.LAYER_WORLD))
	var out := PackedVector3Array()
	for j in N - 1:
		for i in N - 1:
			var four := [hits[j * N + i], hits[j * N + i + 1], hits[(j + 1) * N + i + 1], hits[(j + 1) * N + i]]
			# an edge between two rays: no triangle goes over it
			if four.any(func(h: Dictionary) -> bool: return h.is_empty() or h.normal.dot(four[0].normal if four[0] else Vector3.ZERO) < 0.95):
				continue
			for k: int in [0, 2, 1, 0, 3, 2]:
				out.append(four[k].position)
	return out


## The part of the triangles inside the box `frame` (−1..1 on each axis) as a mesh with the uv of `tile`; null = none.
static func cut(faces: PackedVector3Array, frame: Transform3D, tile: Rect2) -> ArrayMesh:
	var inverse := frame.affine_inverse()
	var n := frame.basis.z.normalized()
	var at := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uv := PackedVector2Array()
	for t in range(0, faces.size(), 3):
		var side := (faces[t + 2] - faces[t]).cross(faces[t + 1] - faces[t]).normalized()
		if side.dot(n) < 0.0:
			side = -side                       # the walls are closed bodies, their faces can turn either way
		if side.dot(n) < 0.35:
			continue
		var poly := PackedVector3Array([inverse * faces[t], inverse * faces[t + 1], inverse * faces[t + 2]])
		for axis in 3:
			for s: float in [1.0, -1.0]:
				poly = _clip(poly, axis, s)
		if poly.size() < 3:
			continue
		var turned := (frame * poly[2] - frame * poly[0]).cross(frame * poly[1] - frame * poly[0]).dot(side) < 0.0
		var along := (frame.basis.x - side * frame.basis.x.dot(side)).normalized()
		for i in range(1, poly.size() - 1):
			for q: Vector3 in ([poly[0], poly[i + 1], poly[i]] if turned else [poly[0], poly[i], poly[i + 1]]):
				at.append(frame * q + side * LIFT)
				normals.append(side)
				tangents.append_array([along.x, along.y, along.z, 1.0])
				uv.append(tile.position + tile.size * Vector2(0.5 + q.x * 0.49, 0.5 - q.y * 0.49))
	if at.is_empty():
		return null
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = at
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_TANGENT] = tangents
	a[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh


static func _clip(poly: PackedVector3Array, axis: int, s: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := 1.0 - s * a[axis]
		var db := 1.0 - s * b[axis]
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out
