class_name WorksHeap
extends Node3D
## The picture of the walls in one cell of the map: one MultiMesh for each mesh and level that is there now. The node stands at the
## middle of its cell, so the frustum and the lamps of a cell are its own. The boxes for `Occlusion` are here too (`version`).

const BOX := AABB(Vector3(-1.7, -0.7, -1.7), Vector3(3.4, 2.5, 3.4))      ## a piece in the axes of the world, round its place

## A MultiMesh is known by [far, kind or shape, stage or level]; SHADOW = the boxes in the sacks that cast the shadow of both near levels.
const SHADOW := [false, -1, -1]
const ROPE := -2                  ## in place of a shape: the pegs and the rope of a site, one mesh for each kind

static var _block: BoxMesh
static var _ropes: Dictionary[int, ArrayMesh] = {}
static var _rope_paint: ShaderMaterial

var version := 0                  ## another number: other nodes or another box
var box := AABB()                 ## in the world
var dirty := false
var drawn := 0                    ## MultiMeshes with something in them

var _nodes: Dictionary[Array, MultiMeshInstance3D] = {}


## Draws `pieces` (Works.Piece) new.
func draw(sacks: Sacks, pieces: Array) -> void:
	dirty = false
	var runs: Dictionary[Array, PackedFloat32Array] = {}
	var bounds := AABB()
	for p: Object in pieces:
		if p.level < 0:
			continue
		var own := AABB(p.place + BOX.position, BOX.size)
		bounds = own if bounds.size == Vector3.ZERO else bounds.merge(own)
		if p.mark:
			_append(runs, [false, ROPE, p.kind], p.mark)
		if p.level == 2 and p.far:
			_append(runs, [true, p.kind, p.stage], p.far)
			continue
		for shape: int in p.near:
			_append(runs, [false, shape, mini(p.level, 1)], p.near[shape])
		_append(runs, SHADOW, p.shade)
	drawn = 0
	for key in _nodes.keys():
		if not runs.has(key):
			_nodes[key].free()
			_nodes.erase(key)
	for key in runs:
		var node: MultiMeshInstance3D = _nodes.get(key)
		if node == null:
			node = _node(sacks, key)
			_nodes[key] = node
		var n := runs[key].size() / 16
		if node.multimesh.instance_count != n:
			node.multimesh.instance_count = n
		node.multimesh.buffer = runs[key]
		if node.layers == Occlusion.HIDDEN:      # its box is another one now: it shows until the next look of Occlusion
			node.layers = Occlusion.layers_of(node)
		node.custom_aabb = AABB(bounds.position - position, bounds.size)
		drawn += 1
	box = bounds
	version += 1


func nodes() -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for key in _nodes:
		if key != SHADOW:
			out.append(_nodes[key])
	return out


static func _append(runs: Dictionary[Array, PackedFloat32Array], key: Array, buffer: PackedFloat32Array) -> void:
	if buffer.is_empty():
		return
	if runs.has(key):
		runs[key].append_array(buffer)
	else:
		runs[key] = buffer.duplicate()


func _node(sacks: Sacks, key: Array) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	if key == SHADOW:
		if _block == null:
			_block = BoxMesh.new()      # 1 m; the shape is in the pose of an instance
			_block.material = sacks.near_material
		node.multimesh.mesh = _block
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	elif key[1] is int and key[1] == ROPE:
		node.multimesh.mesh = _rope(key[2])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		node.multimesh.mesh = sacks.piece(key[1], key[2]) if key[0] else sacks.sack(key[1], key[2])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


static func rope_material() -> ShaderMaterial:
	if _rope_paint == null:
		var paint := StandardMaterial3D.new()
		paint.resource_name = "site_rope"
		paint.albedo_color = Color(0.62, 0.52, 0.36)      # no colours in the mesh: a MultiMesh without colours of its own makes them black
		paint.roughness = 0.9
		_rope_paint = Lit.from(paint)
	return _rope_paint


## 4 pegs round the foot of a piece and a rope from peg to peg.
static func _rope(k: int) -> ArrayMesh:
	if _ropes.has(k):
		return _ropes[k]
	var kind: Dictionary = WorksLayout.WALLS.kinds[k]
	var half := WorksLayout.half_of(kind)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector3] = []
	for side: float in [-0.24, 0.24]:
		var row: Array[Vector3] = [WorksLayout.on_line(kind, -half) * Vector3(0, 0, side), WorksLayout.on_line(kind, half) * Vector3(0, 0, side)]
		for p in row:
			_stick(tool, p + Vector3.DOWN * 0.1, p + Vector3.UP * 0.3, 0.018)
		if kind.legs.size() > 1:
			row.insert(1, Vector3(0, 0, side * 1.4))
		if side > 0.0:
			row.reverse()
		ring.append_array(row)
	for i in ring.size():
		_stick(tool, ring[i] + Vector3.UP * 0.24, ring[(i + 1) % ring.size()] + Vector3.UP * 0.24, 0.006)
	tool.generate_normals()
	_ropes[k] = tool.commit()
	_ropes[k].surface_set_material(0, rope_material())
	return _ropes[k]


static func _stick(tool: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var way := (b - a).normalized()
	var x := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP).normalized() * r
	var y := way.cross(x)
	var corners: Array[Vector3] = [x + y, y - x, -x - y, x - y]
	for i in 4:
		var c := corners[i]
		var d := corners[(i + 1) % 4]
		for p: Vector3 in [a + c, b + d, b + c, a + c, a + d, b + d]:
			tool.add_vertex(p)


## One instance in the order of `MultiMesh.buffer`.
static func instance(pose: Transform3D, four: Color) -> PackedFloat32Array:
	var b := pose.basis
	var o := pose.origin
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, four.r, four.g, four.b, four.a])
