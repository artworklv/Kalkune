class_name QuestThings
extends Node3D
## The things of the missions that lie in the world: parcels and supply crates.

const COLORS := {"paper": [0x8d6b45, 0.85, 0.0], "string": [0xc9b890, 0.85, 0.0], "wood": [0x55603a, 0.8, 0.0], "edge": [0x3a4327, 0.7, 0.0], "steel": [0x8a8d8f, 0.45, 0.8],
	"white": [0xd8d4c8, 0.85, 0.0]}

var _world: World
var _materials: Dictionary[String, Material] = {}
var _items: Dictionary[String, Node3D] = {}
var _kinds: Dictionary[String, String] = {}
var _waits: Dictionary[String, Vector3] = {}      ## things whose ground is not loaded yet
var _look_in := 0.0


func _init(world: World) -> void:
	_world = world
	name = "Things"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## The mesh of a model file with the light of the module `environment`.
static func lit(mesh: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var from := mesh.surface_get_material(s)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, Lit.whiten(mesh.surface_get_arrays(s)))
		out.surface_set_material(s, Lit.from(from) if from is BaseMaterial3D else from)
	return out


func _material(title: String) -> Material:
	if not _materials.has(title):
		var c: Array = COLORS[title]
		var m := ShaderMaterial.new()
		m.shader = preload("res://people/plain.gdshader")
		var color := Color.hex((c[0] << 8) | 0xff)
		m.set_shader_parameter("tone", color)
		m.set_shader_parameter("rough", c[1])
		m.set_shader_parameter("metal", c[2])
		_materials[title] = m
	return _materials[title]


func _box(to: Node3D, material: String, at: Vector3, size: Vector3) -> void:
	var n := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(material)
	n.mesh = mesh
	n.position = at
	to.add_child(n)


## `kind`: crate, bring, find (a hidden thing).
func make(kind: String) -> Node3D:
	var g := Node3D.new()
	match kind:
		"crate":
			_box(g, "wood", Vector3(0, 0.27, 0), Vector3(0.92, 0.46, 0.56))
			for x: float in [-0.4, 0.0, 0.4]:
				_box(g, "edge", Vector3(x, 0.27, 0), Vector3(0.07, 0.5, 0.6))
			for y: float in [0.05, 0.49]:
				_box(g, "edge", Vector3(0, y, 0), Vector3(0.96, 0.05, 0.6))
			for x: float in [-0.24, 0.24]:
				_box(g, "steel", Vector3(x, 0.42, 0.3), Vector3(0.06, 0.1, 0.02))
			_box(g, "white", Vector3(0, 0.29, 0.302), Vector3(0.17, 0.05, 0.004))
			_box(g, "white", Vector3(0, 0.29, 0.303), Vector3(0.05, 0.17, 0.004))
		_:
			var s := 0.7 if kind == "find" else 1.0
			_box(g, "paper", Vector3(0, 0.12, 0) * s, Vector3(0.38, 0.24, 0.28) * s)
			_box(g, "string", Vector3(0, 0.12, 0) * s, Vector3(0.385 * s, 0.245 * s, 0.02))
			_box(g, "string", Vector3(0, 0.12, 0) * s, Vector3(0.02, 0.245 * s, 0.285 * s))
	return g


## The thing `key` of the kind `kind` lies at `at`; "" = nothing lies there.
func put(key: String, kind: String, at: Vector3, turn := 0.0) -> void:
	if _kinds.get(key, "") != kind:
		take(key)
		if kind:
			_items[key] = make(kind)
			_kinds[key] = kind
			add_child(_items[key])
	if kind.is_empty() or not at.is_finite():
		return
	_items[key].position = at
	_items[key].rotation.y = turn
	if not _ground(key, at):
		_waits[key] = at


## The thing lies on the ground. Away from its ground grid the server knows only the height of a player near it.
func _ground(key: String, at: Vector3) -> bool:
	for up: float in [1.0, 5.0, 14.0]:
		var hit := _world.ray(at + Vector3(0, up, 0), at + Vector3(0, -14, 0), Site.LAYER_WORLD)
		if hit:
			_items[key].position = hit.position
			return true
	return false


func _process(delta: float) -> void:
	_look_in -= delta
	if _waits.is_empty() or _look_in > 0.0:
		return
	_look_in = 0.5
	for key: String in _waits.keys():
		if _ground(key, _waits[key]):
			_waits.erase(key)


func take(key: String) -> void:
	_waits.erase(key)
	if _items.has(key):
		_items[key].queue_free()
		_items.erase(key)
		_kinds.erase(key)


func clear() -> void:
	for key: String in _items.keys():
		take(key)


func count() -> int:
	return _items.size()
