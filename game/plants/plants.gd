extends Node3D
## Module `plants`: the trees and how they fall (trees.gd, tree_fall.gd), the lawns (grass.gd), the reeds (reeds.gd), the pond
## with its willows, and the furniture that the room planner added (furniture.js of the old game).

const Trees := preload("res://plants/trees.gd")
const Falls := preload("res://plants/tree_fall.gd")
const Grass := preload("res://plants/grass.gd")
const Reeds := preload("res://plants/reeds.gd")
const Water := preload("res://plants/water.gd")

var _pieces: Array[StaticBody3D] = []         ## the furniture of plants.json
var trees := Trees.new()
var falls := Falls.new()
var grass := Grass.new()
var reeds := Reeds.new()
var logs := Logs.new()                ## the trunks that lie

var _world: World
var _ring := PackedVector2Array()


func setup(world: World) -> void:
	_world = world
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF      # its things move in _process
	for p: Array in world.meta.pond.poly:
		_ring.append(Vector2(p[0], p[1]))
	var pack := Pack.open(await Files.fetch("models", Files.PLANTS))
	if pack == null:
		push_error("plants: no data")
		return
	falls.logs = logs
	for part: Node in [trees, falls, logs, grass, reeds]:
		part.name = part.get_script().resource_path.get_file().get_basename()
		add_child(part)
	await trees.setup(world, pack)
	falls.setup(world, trees)
	logs.setup(world, trees, falls)
	await get_tree().process_frame      # the loading page moves between the long steps
	grass.setup(world, pack)
	await get_tree().process_frame
	reeds.setup(pack)
	_dress_pond()
	await get_tree().process_frame
	_furnish(pack)
	world.built.connect(_listen, CONNECT_ONE_SHOT)
	if world.player:
		world.player.collision_mask |= Trees.LAYER_TRUNKS
	var environment := world.module(&"environment")
	if environment:
		set_graphics(environment.graphics)
	var net := world.module(&"net")
	if net:
		net.event.connect(_on_event)
		net.welcomed.connect(func() -> void: _welcome(net.welcome.get("town", {})))
		if not net.welcome.is_empty():
			_welcome(net.welcome.get("town", {}))
	var territory := world.module(&"territory")      # it started before: the tiles that are there already
	if territory and territory.has_method("plants_ready"):
		territory.plants_ready()


func _welcome(town: Dictionary) -> void:
	falls.set_server(town.get("trees", []), town.get("tcuts", []), town.get("logs", []))


## `destruction` starts after this module.
func _listen() -> void:
	var destruction := _world.module(&"destruction")
	if destruction == null:
		return
	destruction.hole_made.connect(func(_house: int, at: Vector3, radius: float) -> void: _look_at_pieces(at, radius + 1.5))
	destruction.crater_made.connect(func(at: Vector3, radius: float, _bowl: float, _kind: int) -> void:
		trees.ground_changed(at, radius)
		grass.ground_changed())
	destruction.restored.connect(func(_house: int) -> void:
		_look_at_pieces(Vector3.ZERO, INF)
		trees.ground_changed()
		grass.ground_changed())


func _on_event(ev: Dictionary) -> void:
	match ev.get("t", ""):
		"trees":
			falls.lean(ev.f, ev.get("v", 0.0))
		"logs":
			logs.take(ev.f)
		"tcut":
			falls.clean(ev.f)
		"notch":
			falls.notch(int(ev.i), int(ev.d), int(ev.y), float(ev.s))
		"crack":
			falls.crack(int(ev.i), int(ev.d), int(ev.y))
		"welcome":
			falls.notches.clear()
			for n: Array in ev.get("notches", []):
				falls.notch(int(n[0]), int(n[1]), int(n[2]), n[3] / 10.0)
		"treeset":
			falls.put(ev.f)
		"treset":
			falls.set_server([])


# ---------------------------------------------------------------- the pond
func _dress_pond() -> void:
	var given := {}
	for node in _world.site.get_children():
		if not node is MeshInstance3D or node.material_override == null:
			continue
		match node.material_override.resource_name:
			"k16_pond_water":
				node.material_override = Water.material("pond")
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"k16_pond_willow":
				var leaves: ShaderMaterial = node.material_override
				leaves.set_shader_parameter("leaves", true)
				leaves.set_shader_parameter("one_side", false)      # a card has one face for both sides (web/src/site.js, `strands`)
				leaves.set_shader_parameter("role", Site.Role.LOOSE)      # no hole cuts it
				for map in ["texels", "relief_on"]:
					leaves.set_shader_parameter(map, false)
		given[node] = node.material_override
	for list: Array in _world.site._wardrobe.values():      # a house with a hole gets its own materials: not these
		for entry: Array in list:
			if entry[0].material_override != entry[1]:
				entry[1] = given[entry[0]]
				entry[2] = given[entry[0]]


func water_material(kind: String) -> ShaderMaterial:
	return Water.material(kind)


## The water of the pond over a place (m), 0 outside of it.
func water_depth(at: Vector3) -> float:
	return maxf(0.0, _world.meta.pond.water - at.y) if Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), _ring) else 0.0


# ---------------------------------------------------------------- the furniture
func _furnish(pack: Pack) -> void:
	var paint := StandardMaterial3D.new()
	paint.resource_name = "k16_furn_cc0"
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.8
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var warm := paint.duplicate()
	warm.albedo_color = Color(0.94, 0.92, 0.87).linear_to_srgb()
	var looks := {"": Lit.from(paint), "20": Lit.from(warm)}
	for title: String in pack.doc.furniture.shapes:
		var s: Dictionary = pack.doc.furniture.shapes[title]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pack.vec3(s.pos)
		var normals := pack.vec3(s.nor)
		for i in normals.size():
			normals[i] = normals[i].normalized()
		a[Mesh.ARRAY_NORMAL] = normals
		a[Mesh.ARRAY_COLOR] = pack.colors(s.col)
		var uv := PackedVector2Array()      # it has no picture, but the vertices of the vehicles: another form is one more pipeline
		uv.resize(normals.size())
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_INDEX] = pack.ints(s.idx)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var size := Vector3(s.size[0], s.size[1], s.size[2])
		for house: String in looks:
			var places: Array = pack.doc.furniture.places.filter(func(p: Dictionary) -> bool: return p.shape == title and (p.house == "20") == (house == "20"))
			for p: Dictionary in places:
				var body := StaticBody3D.new()
				body.collision_layer = Site.LAYER_WORLD
				body.collision_mask = 0
				body.set_meta("surface", "soft" if p.soft else "wood")
				body.transform = Transform3D(Basis(Vector3.UP, p.yaw).scaled_local(Vector3.ONE * p.scale), Vector3(p.at[0], p.at[1], p.at[2]))
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = size
				shape.shape = box
				shape.position.y = size.y / 2.0
				var node := MeshInstance3D.new()
				node.mesh = mesh
				node.material_override = looks[house]
				node.visibility_range_end = 60.0
				body.add_child(shape)
				body.add_child(node)
				add_child(body)
				_pieces.append(body)


## A hole takes the furniture that stands in it, a mended house has it again.
func _look_at_pieces(at: Vector3, radius: float) -> void:
	await get_tree().physics_frame           # the hole is in the picture of the holes after this signal
	await get_tree().physics_frame
	var destruction := _world.module(&"destruction")
	for body in _pieces:
		if body.position.distance_to(at) > radius:
			continue
		var gone: bool = destruction.in_hole(body.to_global((body.get_child(0) as Node3D).position))
		body.visible = not gone
		body.collision_layer = 0 if gone else Site.LAYER_WORLD


# ---------------------------------------------------------------- for the other modules
func set_graphics(options: Dictionary) -> void:
	var ao: bool = options.get("ao", true)
	trees.set_ao(ao)
	grass.set_ao(ao)
	if trees.volume != options.get("trees3d", true):
		trees.set_volume(options.trees3d)
	if grass.enabled != options.get("grass", true):
		grass.set_enabled(options.grass)
		reeds.set_enabled(options.grass)


func add_trees(key: String, rows: Variant, pause := Callable()) -> void:
	await trees.add_set(key, rows, pause)


func remove_trees(key: String) -> void:
	trees.remove_set(key)


func add_reeds(key: String, rows: PackedFloat32Array, at_once := true) -> void:
	reeds.add(key, rows, at_once)


func remove_reeds(key: String) -> void:
	reeds.remove(key)


func add_ground(key: String, meshes: Array) -> void:
	grass.add_ground(key, meshes)


func remove_ground(key: String) -> void:
	grass.remove_ground(key)


## The places of the crowns within `reach` m of (x, z).
func trees_near(x: float, z: float, reach: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for t in trees.near(x, z, reach):
		out.append(t.at + Vector3(0, trees.crown(t).y, 0))
	return out


## A bullet: {tr: [[number of the tree, the damage that fells it, height in dm], ...]} for the message `land`.
func shot(from: Vector3, to: Vector3, damage: float) -> Dictionary:
	return {"tr": falls.shot(from, to, damage)}


func wall(from: Vector3, to: Vector3) -> float:
	return falls.wall(from, to)


func blast(at: Vector3, radius: float, own: bool) -> void:
	falls.blast(at, radius, own)


## See tree_fall.gd: the module `vehicles` calls it for each vehicle in each step of the physics.
func vehicle(id: int, kind: int, own: bool, mass: float, pose: Transform3D, velocity: Vector3, delta: float) -> Vector3:
	return falls.vehicle(id, kind, own, mass, pose, velocity, delta)


## [[place, nose, kind], ...]: the lawn under them is pressed down.
func set_vehicles(list: Array) -> void:
	grass.set_vehicles(list)


## No lawn in these circles: [Vector3(x, z, radius), ...].
func set_bare(list: Array[Vector3]) -> void:
	grass.set_bare(list)


## Down a magnifying sight: half the angle of its field (rad), 0 = none.
func set_sight(field: float) -> void:
	trees.set_sight(field)


## The own vehicle that the camera looks at from outside: its height and its distance (m) in the view, zero = none.
func set_vehicle_seen(middle: Vector2) -> void:
	trees.set_vehicle(middle)
