class_name WorksHeap
extends Node3D
## The picture of the walls in one cell of the map: one MultiMesh for each mesh and level that is there now. The node stands at the
## middle of its cell, so the frustum and the lamps of a cell are its own. The boxes for `Occlusion` are here too (`version`).

const BOX := AABB(Vector3(-1.7, -0.7, -1.7), Vector3(3.4, 2.5, 3.4))      ## a piece in the axes of the world, round its place

## A MultiMesh is known by [far, kind or shape, stage or level]; SHADOW = the boxes in the sacks that cast the shadow of both near levels.
const SHADOW := [false, -1, -1]

static var _block: BoxMesh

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
		if p.level == 2:
			_append(runs, [true, p.kind, p.stage], p.far)
			continue
		for shape: int in p.near:
			_append(runs, [false, shape, p.level], p.near[shape])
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
	else:
		node.multimesh.mesh = sacks.piece(key[1], key[2]) if key[0] else sacks.sack(key[1], key[2])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## One instance in the order of `MultiMesh.buffer`.
static func instance(pose: Transform3D, four: Color) -> PackedFloat32Array:
	var b := pose.basis
	var o := pose.origin
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, four.r, four.g, four.b, four.a])
