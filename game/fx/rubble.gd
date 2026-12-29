class_name FxRubble
extends Node3D
## The pieces that lie round a crater (rubble.js): slabs of asphalt, setts, stones, clods, as its ground had them. They
## come from the place of the crater, not from the blast: a player who joins later sees the same ones.

const NEAR := 110.0         ## m from the eye
const MOVE := 30.0          ## m of way to the next choice
const CAP := 1200

var world: World
var _sets: Dictionary[StringName, MultiMeshInstance3D] = {}
var _at := Vector2.INF
var _stale := true


func _init(game: World) -> void:
	world = game


func changed(..._what: Array) -> void:
	_stale = true


## The hash of noise.js: 32 bits, the same on each page.
static func pcg(x: int, y: int, z: int) -> int:
	x = (x * 1664525 + 1013904223) & 0xffffffff
	y = (y * 1664525 + 1013904223) & 0xffffffff
	z = (z * 1664525 + 1013904223) & 0xffffffff
	x = (x + y * z) & 0xffffffff
	y = (y + z * x) & 0xffffffff
	z = (z + x * y) & 0xffffffff
	x ^= x >> 16
	y ^= y >> 16
	z ^= z >> 16
	x = (x + y * z) & 0xffffffff
	y = (y + z * x) & 0xffffffff
	z = (z + x * y) & 0xffffffff
	return (x ^ y ^ z) & 65535


## Seeded numbers 0..1, as rng() of noise.js.
class Rolls:
	var s: int
	func _init(start: int) -> void:
		s = start & 0xffffffff if start & 0xffffffff else 1
	func next() -> float:
		s = (s + 0x6d2b79f5) & 0xffffffff
		var t := ((s ^ s >> 15) * (1 | s)) & 0xffffffff
		t = ((t + ((t ^ t >> 7) * (61 | t) & 0xffffffff)) & 0xffffffff) ^ t
		return float((t ^ t >> 14) & 0xffffffff) / 4294967296.0


func step(eye: Vector3) -> void:
	var destruction := world.module(&"destruction")
	if destruction == null or not destruction.has_method("crater_list"):
		return
	if not _stale and _at.distance_to(Vector2(eye.x, eye.z)) < MOVE:
		return
	var craters: Array = destruction.crater_list()
	_at = Vector2(eye.x, eye.z)
	_stale = false
	var placed: Dictionary[StringName, int] = {}
	# the newest craters first: with too many pieces the oldest go
	for c in range(craters.size() - 1, -1, -1):
		_lay(craters[c], eye, destruction, placed)
	for title in _sets:
		_sets[title].multimesh.visible_instance_count = placed.get(title, 0)
		_sets[title].visible = placed.has(title)


func _lay(crater: Dictionary, eye: Vector3, destruction: Node, placed: Dictionary[StringName, int]) -> void:
	var at: Vector3 = crater.at
	if Vector2(at.x - eye.x, at.z - eye.z).length() > NEAR:
		return
	var rolls := Rolls.new(pcg(roundi(at.x * 100.0), roundi(at.z * 100.0), roundi(at.y * 100.0)))
	var more := minf(2.2, float(crater.radius) / 1.5)
	for row: Array in Soil.GROUND[int(crater.kind)].lie:
		var title := StringName(row[0])
		var mesh := _set_of(title, destruction)
		if mesh == null:
			continue
		for i in ceili(row[1] * more):
			var a := rolls.next() * TAU
			var d := float(crater.bowl) * (0.55 + 1.5 * rolls.next() ** 1.6)
			var size: float = row[2] + (row[3] - row[2]) * rolls.next() ** 1.7
			var turn := rolls.next() * 7.0
			var tilt := Vector2(rolls.next() - 0.5, rolls.next() - 0.5) * 1.1
			var x := at.x + cos(a) * d
			var z := at.z + sin(a) * d
			var n: int = placed.get(title, 0)
			if n >= CAP or not destruction.is_free(x, z):
				continue
			var y: float = destruction.surface(x, z) + size * (0.12 if title == &"asphalt" else 0.3)
			mesh.set_instance_transform(n, Transform3D(Basis.from_euler(Vector3(tilt.x, turn, tilt.y), EULER_ORDER_XYZ).scaled(Vector3.ONE * size), Vector3(x, y, z)))
			placed[title] = n + 1


func _set_of(title: StringName, destruction: Node) -> MultiMesh:
	if _sets.has(title):
		return _sets[title].multimesh
	var shape: Dictionary = destruction.shapes.get(title, {})
	if shape.is_empty():
		return null
	var node := MultiMeshInstance3D.new()
	node.name = "rubble_%s" % title
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true      # as debris.gd
	node.multimesh.mesh = shape.mesh
	node.multimesh.instance_count = CAP
	node.multimesh.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	node.material_override = shape.material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_sets[title] = node
	return node.multimesh
