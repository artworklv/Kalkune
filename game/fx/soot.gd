class_name FxSoot
extends Node3D
## The soot of a blast (soot.js): a mark of some metres lies only where a surface is, never over a hole, past the edge of a wall
## or where a fence stood. A grid of cells over the mark: rays look for the surface behind each corner; a cell at an edge is
## divided down to 1 / FINE of the mark. After each change of the walls the marks are made again, one in a frame.

const CAP := 32                    ## marks
const COARSE := 4                  ## cells of a side: always, at most (powers of 2)
const FINE := 32
const REACH := 0.3                 ## m: the surface is so near to the plane of the mark
const LIFT := 0.004                ## m over the surface
const THINGS := 128                ## layer of the fences and posts of the streets
const HALF := 2 * FINE             ## half cells of the finest size on a side: so each cell has a middle

class Mark:
	var at: Vector3
	var frame: Basis               ## x and y = the sides with their lengths, z = the unit normal
	var node: MeshInstance3D
	var due := true

var marks: Array[Mark] = []        ## the oldest first
var _world: World
var _material: Material
var _tile: Rect2
var _ray := PhysicsRayQueryParameters3D.new()


## `material` = that of the marks, `tile` = the place of the soot in its texture.
func _init(world: World, material: Material, tile: Rect2) -> void:
	_world = world
	_material = material
	_tile = tile
	_ray.collision_mask = Site.LAYER_WORLD | THINGS


## A mark of w × h metres round `at` on the plane with the normal `normal`; `along` = the direction of its long side, else it is
## turned at random.
func add(at: Vector3, normal: Vector3, w: float, h := 0.0, along := Vector3.ZERO) -> void:
	var n := normal.normalized()
	var u := along - n * along.dot(n)
	if u.length_squared() < 1e-6:
		u = n.cross(Vector3.RIGHT if absf(n.y) > 0.9 else Vector3.UP).normalized().rotated(n, randf() * TAU)
	u = u.normalized()
	var m := Mark.new()
	m.at = at
	m.frame = Basis(u * w, n.cross(u) * (h if h > 0.0 else w), n)
	marks.append(m)
	if marks.size() > CAP:
		_drop(marks[0])


## The walls changed, or something that is no wall went (a fence): the marks look again.
func changed(..._what: Array) -> void:
	for m in marks:
		m.due = true


func clear() -> void:
	while marks:
		_drop(marks[0])


## One mark in a frame.
func step() -> void:
	for m in marks:
		if m.due:
			m.due = false
			if not _make(m):
				_drop(m)
			return


func _drop(m: Mark) -> void:
	marks.erase(m)
	if m.node:
		m.node.queue_free()


func _make(m: Mark) -> bool:
	var space := _world.get_world_3d().direct_space_state
	var n := m.frame.z
	var mesh := build(func(u: float, v: float) -> Dictionary:
		var from := m.at + m.frame.x * u + m.frame.y * v + n * REACH
		_ray.from = from
		_ray.to = from - n * 2.0 * REACH
		var hit := space.intersect_ray(_ray)
		return hit if hit and hit.normal.dot(n) >= 0.5 else {}, m.frame.x.normalized(), _tile)
	if mesh == null:
		return false
	if m.node == null:
		m.node = MeshInstance3D.new()
		m.node.material_override = _material
		m.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m.node)
	m.node.mesh = mesh
	return true


## The mesh of a mark, null = no surface is there. `look(u, v)` = {position, normal} of the surface there, or {}; u and v = −0.5..0.5.
static func build(look: Callable, along: Vector3, tile: Rect2) -> ArrayMesh:
	var known: Dictionary[Vector2i, Dictionary] = {}
	var at := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uv := PackedVector2Array()
	var see := func(c: Vector2i) -> Dictionary:
		if not known.has(c):
			known[c] = look.call(float(c.x) / HALF - 0.5, float(c.y) / HALF - 0.5)
		return known[c]
	var todo: Array[Vector3i] = []         # x, y, side
	for i in COARSE:
		for k in COARSE:
			todo.append(Vector3i(i, k, 1) * (HALF / COARSE))
	while todo:
		var c: Vector3i = todo.pop_back()
		var s := c.z
		var corners: Array[Vector2i] = [Vector2i(c.x, c.y), Vector2i(c.x + s, c.y), Vector2i(c.x + s, c.y + s), Vector2i(c.x, c.y + s)]
		var hits: Array[Dictionary] = []
		var found := 0
		for corner in corners:
			hits.append(see.call(corner))
			found += int(not hits[-1].is_empty())
		found += int(not see.call(Vector2i(c.x + s / 2, c.y + s / 2)).is_empty())
		if found == 5:
			for j: int in [0, 2, 1, 0, 3, 2]:      # clockwise from the front
				var n: Vector3 = hits[j].normal
				var side := (along - n * along.dot(n)).normalized()
				at.append(hits[j].position + n * LIFT)
				normals.append(n)
				tangents.append_array([side.x, side.y, side.z, 1.0])
				uv.append(tile.position + tile.size * Vector2(float(corners[j].x) / HALF, 1.0 - float(corners[j].y) / HALF))
		elif s > 2 and (found or s > HALF / 8):
			var h := s / 2
			for q: Vector2i in [Vector2i(0, 0), Vector2i(h, 0), Vector2i(0, h), Vector2i(h, h)]:
				todo.append(Vector3i(c.x + q.x, c.y + q.y, h))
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
