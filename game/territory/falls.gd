class_name TownFalls
extends Node3D
## The falls of the streams (falls.js of the old game): the water that leaves the culvert at the ruin of the mill. The data
## come with the water file of a tile: the edge, the way of the water, the width and the height. 4 parts in one mesh: the
## sheet that breaks up on its way down, the foam at the foot, the drops, the mist over it.

const RANGE := 90.0
const ROWS := 14
const COLS := 16
const DROPS := 90
const MIST := 12

var _material := ShaderMaterial.new()


func _init() -> void:
	_material.shader = load("res://territory/falls.gdshader")
	_material.render_priority = 3      # after the water


func add(tile: Node3D, list: Array) -> void:
	for f: Dictionary in list:
		var node := MeshInstance3D.new()
		node.mesh = _mesh(f.w, f.h, f.run)
		node.material_override = _material
		node.position = Vector3(f.x, f.y, f.z)
		node.rotation.y = atan2(-f.dz, f.dx)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = RANGE
		tile.add_child(node)


static func _rand(k: float) -> float:
	var s := sin(k * 127.1 + 311.7) * 43758.5453
	return s - floorf(s)


## In its own frame: x = the way of the water, y = up, z = along the edge; the origin is the middle of the edge.
func _mesh(w: float, h: float, run: float) -> ArrayMesh:
	var pos := PackedVector3Array()
	var uv := PackedVector2Array()
	var a := PackedFloat32Array()
	var index := PackedInt32Array()
	var quad := func(p: int, q: int, r: int, s: int) -> void: index.append_array([p, q, r, p, r, s])
	# the foam lies on the pool: it is drawn first
	var low := -h + 0.025
	const F := 10
	for i in F + 1:
		for j in F + 1:
			pos.append(Vector3(run - 0.45 + 2.3 * i / F, low, (float(j) / F - 0.5) * (w + 1.5)))
			uv.append(Vector2(0.25 + 0.75 * i / F, float(j) / F))
			a.append_array([1, 0, 0, 0])
	for i in F:
		for j in F:
			quad.call(i * (F + 1) + j, i * (F + 1) + j + 1, (i + 1) * (F + 1) + j + 1, (i + 1) * (F + 1) + j)
	# the sheet: a parabola
	var first := pos.size()
	for i in ROWS + 1:
		var k := float(i) / ROWS
		for j in COLS + 1:
			pos.append(Vector3(-0.12 + (run + 0.12) * k, 0.015 - h * k * k, (float(j) / COLS - 0.5) * w * (1.0 - 0.06 * k)))
			uv.append(Vector2(float(j) / COLS, k))
			a.append_array([0, 0, 0, 0])
	for i in ROWS:
		for j in COLS:
			var p := first + i * (COLS + 1) + j
			quad.call(p, p + 1, p + COLS + 2, p + COLS + 1)
	for part: Vector2i in [Vector2i(DROPS, 2), Vector2i(MIST, 3)]:
		for k in part.x:
			var p := pos.size()
			for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				pos.append(Vector3(run - 0.1 + 0.3 * _rand(k + 900), low + 0.03, (_rand(k + 500) - 0.5) * w))
				uv.append(c)
				a.append_array([part.y, _rand(k * 3 + part.y), _rand(k * 3 + 1 + part.y), _rand(k * 3 + 2 + part.y)])
			quad.call(p, p + 1, p + 2, p + 3)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_CUSTOM0] = a
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.custom_aabb = AABB(Vector3(run - h - 2.5, -h - 2.5, -h - 2.5), Vector3.ONE * (2.0 * h + 5.0))
	return mesh
