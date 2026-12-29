extends Node3D
## The pieces that a blast throws: brick, concrete, earth, asphalt, setts … (destruction.js `spawnChunk`, `moveDebris` and
## ground.js of the old game). Each kind is one MultiMesh; a piece flies, bounces, and stays where it lies until 1600 newer
## ones came. Their flight is of this client only.

const CAP := 1600
const GRAVITY := 9.81
const LIFE := 12.0
const SMOOTH := 25.0             ## m

## What a blast throws out of the ground of each kind: [piece, number, smallest and largest size in m]; `up` = its lift. The last
## one = a blast in a crater.
const THROWN: Array[Dictionary] = [
	{"up": 1.0, "pieces": [["soil", 36, 0.03, 0.17]]},
	{"up": 0.8, "pieces": [["asphalt", 24, 0.06, 0.26], ["gravel", 26, 0.02, 0.06], ["soil", 8, 0.03, 0.1]]},
	{"up": 0.85, "pieces": [["sett", 26, 0.065, 0.095], ["gravel", 14, 0.02, 0.05]]},
	{"up": 0.85, "pieces": [["paver", 24, 0.05, 0.14], ["gravel", 14, 0.02, 0.05]]},
	{"up": 0.75, "pieces": [["concrete", 34, 0.04, 0.2], ["gravel", 14, 0.02, 0.05]]},
	{"up": 0.9, "pieces": [["gravel", 70, 0.02, 0.07]]},
	{"up": 1.15, "pieces": [["sand", 26, 0.02, 0.07]]},
	{"up": 1.1, "pieces": [["soil", 30, 0.03, 0.16], ["gravel", 14, 0.02, 0.06]]},
]
## The same for a wall, a slab, a roof that a blast does not break through, by its surface.
const CHIPPED: Dictionary[String, Dictionary] = {
	"plaster": {"up": 0.4, "pieces": [["concrete", 22, 0.02, 0.1]]},
	"brick": {"up": 0.4, "pieces": [["brick", 26, 0.03, 0.11]]},
	"tile": {"up": 0.4, "pieces": [["concrete", 24, 0.02, 0.06]]},
	"wood": {"up": 0.5, "pieces": [["wood", 34, 0.03, 0.12]]},
	"metal": {"up": 0.5, "pieces": []},
	"soft": {"up": 0.5, "pieces": []},
	"asphalt": {"up": 0.6, "pieces": [["asphalt", 16, 0.04, 0.14], ["gravel", 16, 0.02, 0.05]]},
	"grass": {"up": 0.8, "pieces": [["soil", 18, 0.03, 0.1]]},
}

class Piece:
	var kind: Heap
	var index: int
	var at: Vector3
	var speed: Vector3
	var turn: Basis
	var axis: Vector3
	var spin: float
	var size: float
	var age := 0.0
	var wait := 0.0               ## the time since its last ray

class Heap:
	var mesh: MultiMesh
	var next := 0
	var owners: PackedInt32Array = []

var shapes: Dictionary[StringName, Dictionary] = {}
var _heaps: Dictionary[StringName, Heap] = {}
var _flying: Array[Piece] = []
var _query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, Site.LAYER_WORLD)
var _odd := false


func setup(home: Node3D) -> void:
	var site: Site = home.world.site
	var rock := _rock(Vector3.ONE)
	var slab := _rock(Vector3(1.15, 0.26, 0.95))
	for d: Array in [[&"brick", "k16_brick", rock], [&"concrete", "k16_concrete", rock], [&"soil", 0x3a2a1d, rock, 0.95], [&"asphalt", 0x2e2d2c, slab, 0.9],
			[&"sett", 0x857c72, _box(Vector3(1.15, 0.95, 1.1)), 0.8], [&"paver", 0x9b958a, slab, 0.9], [&"gravel", 0x8b8377, rock, 0.9],
			[&"sand", 0xa88f68, rock, 0.9], [&"wood", 0x8d6d4a, _box(Vector3(0.16, 0.1, 1.9)), 0.9]]:
		var title: String = d[1] if d[1] is String else "piece_%s" % d[0]
		if d[1] is int:
			site.define(title, Color.hex((int(d[1]) << 8) | 255).srgb_to_linear(), d[3])
		var heap := Heap.new()
		heap.mesh = MultiMesh.new()
		heap.mesh.transform_format = MultiMesh.TRANSFORM_3D
		heap.mesh.use_custom_data = true      # nothing is in it: the form of the holes of the dead
		heap.mesh.mesh = d[2]
		heap.mesh.instance_count = CAP
		heap.mesh.visible_instance_count = 0
		heap.owners.resize(CAP)
		var node := MultiMeshInstance3D.new()
		node.multimesh = heap.mesh
		node.material_override = _look(site.material(title, -1, Site.Role.LOOSE))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 400, 8000))
		add_child(node)
		_heaps[d[0]] = heap
		shapes[d[0]] = {"mesh": d[2], "material": node.material_override}


## The material `from` of the site in the shader of the holes of the dead.
static func _look(from: ShaderMaterial) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.resource_name = from.resource_name
	out.shader = preload("res://zombies/burrow.gdshader")
	for p: Dictionary in out.shader.get_shader_uniform_list():
		var given: Variant = from.get_shader_parameter(p.name)
		if given != null:
			out.set_shader_parameter(p.name, given)
	out.set_shader_parameter("loose", true)
	return out


func throw(kind: StringName, at: Vector3, speed: Vector3, size: float, owner_house := -1) -> void:
	var heap := _heaps[kind]
	var p := Piece.new()
	p.kind = heap
	p.index = heap.next
	heap.next = (heap.next + 1) % CAP
	heap.owners[p.index] = owner_house
	heap.mesh.visible_instance_count = maxi(heap.mesh.visible_instance_count, p.index + 1)
	if _flying.size() >= CAP:
		_flying.pop_front()
	p.at = at
	p.speed = speed
	p.turn = Basis.from_euler(Vector3(randf() * 6, randf() * 6, randf() * 6))
	var w := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 14.0
	p.spin = w.length()
	p.axis = w.normalized() if p.spin > 0.01 else Vector3.UP
	p.size = size
	_flying.append(p)
	heap.mesh.set_instance_transform(p.index, Transform3D(p.turn.scaled(Vector3.ONE * size), at))


## What flies out of the ground or of a wall that stands. `reach` = the radius of the place that breaks, `n` = the way out.
func eject(spec: Dictionary, at: Vector3, power: float, reach: float, n: Vector3) -> void:
	var root := sqrt(power)
	for q: Array in spec.pieces:
		for i in int(q[1] * power):
			var w := _any_way()
			w -= n * w.dot(n)      # along the surface
			var from: Vector3 = at + w * randf() * reach * 0.5 + n * 0.1
			w = w * (2.0 + randf() * 4.0) + n * (3.0 + randf() * 8.0) * root * (0.35 + 0.65 * float(spec.up))
			if n.y < 0.5:
				w.y += 1.0 + randf() * 2.0
			# each sett is whole
			var part := randf() if q[0] == "sett" else pow(randf(), 2) * minf(1.3, root)
			throw(q[0], from, w, lerpf(q[2], q[3], part))


## Earth and stones that a blast deep in the ground shoots straight up: `k` 1 = about 14 m high.
func fountain(at: Vector3, k: float) -> void:
	for row: Array in [["soil", 34, 0.05, 0.2], ["gravel", 16, 0.03, 0.09]]:
		for i in int(row[1] * k):
			var w := _any_way()
			w.y = 0.0
			throw(row[0], at + w * 0.35 * randf() + Vector3(0, 0.1, 0), w * randf_range(0.2, 1.3) + Vector3.UP * randf_range(7.0, 17.0) * sqrt(k), lerpf(row[2], row[3], pow(randf(), 2)))


## The pieces of a wall in a new hole.
func burst(at: Vector3, power: float, hole: float, share: float, surface: String, house: int) -> void:
	for i in roundi(26.0 * power):
		var w := _any_way()
		var from := at + w * randf() * hole * 0.7
		w *= 4.0 + randf() * 9.0 * sqrt(power)
		w.y += 2.0 + randf() * 3.0
		throw(&"wood" if surface == "wood" else &"brick" if randf() < 0.55 * share else &"concrete", from, w, 0.04 + pow(randf(), 2) * 0.22 * sqrt(power), house)


## The pieces of a house go.
func clear(house: int) -> void:
	for heap: Heap in _heaps.values():
		for i in heap.mesh.visible_instance_count:
			if heap.owners[i] == house:
				heap.mesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_flying = _flying.filter(func(p: Piece) -> bool: return p.kind.owners[p.index] != house)


func flying() -> int:
	return _flying.size()


func _physics_process(delta: float) -> void:
	if _flying.is_empty():
		return
	_odd = not _odd
	var space := get_world_3d().direct_space_state
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else Vector3.INF
	var keep: Array[Piece] = []
	for p in _flying:
		p.age += delta
		p.wait += delta
		# a ray for each second step only: the half of the pieces in turn
		if (p.index & 1 == 1) == _odd:
			keep.append(p)
			if p.at.distance_squared_to(eye) < SMOOTH * SMOOTH:      # near the eye it does not jump
				p.kind.mesh.set_instance_transform(p.index, Transform3D(p.turn.scaled(Vector3.ONE * p.size), p.at + p.speed * p.wait))
			continue
		var dt := p.wait
		p.wait = 0.0
		p.speed.y -= GRAVITY * dt
		var way := p.speed * dt
		_query.from = p.at
		_query.to = p.at + way + way.normalized() * p.size * 0.5
		var hit := space.intersect_ray(_query)
		p.at += way
		p.turn = Basis(p.axis, p.spin * dt) * p.turn
		var rest := p.age > LIFE or p.at.y < -60.0
		if hit:
			var n: Vector3 = hit.normal
			if n.dot(way) > 0.0:
				n = -n
			p.at = hit.position + n * p.size * (0.2 if n.y > 0.5 else 0.5)
			p.speed -= n * 1.35 * p.speed.dot(n)
			p.speed *= 0.62 if n.y > 0.5 else 0.85
			p.spin *= 0.7
			rest = rest or (n.y > 0.5 and p.speed.length_squared() < 0.5)
		p.kind.mesh.set_instance_transform(p.index, Transform3D(p.turn.scaled(Vector3.ONE * p.size), p.at))
		if not rest:
			keep.append(p)
	_flying = keep


static func _any_way() -> Vector3:
	var u := randf() * 2.0 - 1.0
	var a := randf() * TAU
	var s := sqrt(1.0 - u * u)
	return Vector3(s * cos(a), u, s * sin(a))


# a rough stone of 20 faces
static func _rock(scale_by: Vector3) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var t := (1.0 + sqrt(5.0)) / 2.0
	var corners: Array[Vector3] = []
	for c: Array in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
		corners.append(Vector3(c[0], c[1], c[2]).normalized() * Vector3(random.randf_range(0.65, 1.15), random.randf_range(0.55, 1.0), random.randf_range(0.65, 1.15)) * scale_by)
	var faces: Array = [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, faces.size(), 3):
		var a := corners[faces[i]]
		var b := corners[faces[i + 1]]
		var c := corners[faces[i + 2]]
		var n := (b - a).cross(c - a).normalized()
		for v: Vector3 in [a, c, b]:
			tool.set_normal(n)
			tool.set_uv(Vector2(v.x + v.z, v.y) * 0.5)
			tool.set_uv2(Vector2.ZERO)
			tool.add_vertex(v)
	return tool.commit()


static func _box(size: Vector3) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = size
	var mesh := ArrayMesh.new()
	var a := box.get_mesh_arrays()
	a[Mesh.ARRAY_TEX_UV2] = a[Mesh.ARRAY_TEX_UV]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh
