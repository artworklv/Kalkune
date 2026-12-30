extends Node3D
## Holes in the houses, craters in the ground, balconies that fall (destruction.js and terrain.js of the old game). The worker
## (cutter.gd) has the rules and makes the geometry; here its answers go into the textures, the meshes and the bodies, a
## little in each frame. The order of the holes and craters is that of the server, so all clients see the same world.

## A hole of `radius` m at `at` is there now, for the eye and for the physics.
signal hole_made(house: int, at: Vector3, radius: float)
signal solid_cut(index: int)        ## the body `index` of the site has other faces
signal cutting(on: bool)            ## true: the holes of an answer show, its bodies come in the next frames; false: they are there
## A crater is there: `bowl` = the radius of its bowl, `kind` = the ground before it.
signal crater_made(at: Vector3, radius: float, bowl: float, kind: int)
## The house stands again (−1 = all).
signal restored(house: int)

const HITS := 512                   ## of one query of the physics
const KINDS := {"earth": 0, "asphalt": 1, "sett": 2, "paver": 3, "concrete": 4, "gravel": 5, "sand": 6}
const PIT := 7                    ## a blast in a crater: the cover is gone
const NONE := -1
const SOIL: Array[String] = ["farm_soil", "excavated_soil_wall", "dense_sand", "red_mud_stones"]
const SOIL_MAPS: Dictionary[String, StringName] = {"diff": &"soil_color", "nor_gl": &"soil_normal"}
const SOIL_SIDE := 1024           ## px
const HOUSES := 8
const GARAGES := 6
const LAYERS := 256               ## of the crater map (web/src/destruction/index.js)
const PAGE := 66
const SITE := Rect2(-240, -240, 544, 480)
const BUDGET := 3000              ## µs of a frame for the answers of the worker
const EYE_STEP := 48.0            ## m: the camera went on, other pages of the crater map can come
const POWER := {&"heat": 1.0, &"c4": 3.0, &"deep": 2.0, &"brute": 0.6, &"car": 2.0}

class House:
	var rules: PackedVector4Array
	var at: Vector3
	var turn: Basis
	var street: float             ## the ground round it (game height)
	var turned: bool              ## rows of garages, the quarter: no footprint for the craters
	var out: Array                ## the rectangles of the outer wall faces
	var brick: String
	var wood: String
	var slab: String
	var share: float              ## how much of the debris is brick
	var origin: Vector3           ## of the field
	var size: Vector3i
	var cell: float
	var plates: PackedVector3Array
	var layers: Array[PackedByteArray] = []
	var texture: Texture2DArray
	var root: Node3D              ## its frame: the broken edges and the balconies
	var materials: Dictionary[String, ShaderMaterial] = {}
	var pages: Dictionary[int, MeshInstance3D] = {}
	var earth: StaticBody3D       ## the soil behind its basement walls
	var earth_mesh: MeshInstance3D

	func local(p: Vector3) -> Vector3:
		return turn.inverse() * (p - at)


var world: World
var debris: Node3D                ## debris.gd: the pieces that fly
var falls: Node3D                 ## balcony.gd
var gates: Node                   ## gates.gd: gates and doors in holes
var shapes: Dictionary[StringName, Dictionary]:      ## of the pieces: {mesh, material}
	get:
		return debris.shapes
var houses: Array[House] = []
var ready_now := false

var _cutter := Cutter.new()
var _todo: Array[Callable] = []       ## what the answers of the worker still have to change
var _holes: Array[Vector4] = []       ## game coordinates, in the order of the server
var _craters: Array[Dictionary] = []
var _waiting: Array[Vector4] = []     ## craters in ground that is not loaded
var _burrows: Dictionary[int, Vector4] = {}      ## the holes of the dead: they can close, so they are not in the list of the craters
var _held: Dictionary[int, Callable] = {}        ## their answers, which wait for the break
var _map: Texture2DArray
var _kinds: Texture2DArray
var _pages: Dictionary[Vector2i, PackedByteArray] = {}
var _soil: Dictionary[String, StaticBody3D] = {}
var _surfaces: Dictionary[String, MeshInstance3D] = {}
var _soil_material: ShaderMaterial
var _soil_maps: Dictionary[String, Texture2DArray] = {}
var _tile_shapes: Dictionary[String, CollisionShape3D] = {}      ## bodies of the territory that the worker knows
var _tile_grids: Dictionary[String, bool] = {}
var _gone: Array[String] = []
var _eye := Vector2.INF
var _in_crater := false                ## … when the map was restored
var _shake := 0.0
## Measured: the longest work in one frame and the longest single step (µs, its name), the time from the question to the last change (ms).
var stats := {"frame": 0, "hole": 0.0, "worker": 0.0, "step": 0, "name": &""}


func setup(given: World) -> void:
	world = given
	add_child(_cutter)
	debris = preload("res://destruction/debris.gd").new()
	add_child(debris)
	debris.setup(self)
	falls = preload("res://destruction/balcony.gd").new()
	add_child(falls)
	falls.setup(self)
	gates = preload("res://destruction/gates.gd").new()
	add_child(gates)
	gates.setup(self)
	var pack := await _cutter.ask({"op": "init"})
	if pack == null:
		return
	_cutter.again.connect(_tell_again)
	_make_maps()
	_map.update_layer(Image.create_from_data(PAGE, PAGE, false, Image.FORMAT_RGBAH, pack.bytes(pack.doc.noise)), LAYERS - 1)
	for i in HOUSES:
		_make_house(pack, i, pack.doc.houses[i])
	ready_now = true
	var net := world.module(&"net")
	if net:
		net.event.connect(_on_event)
		if not net.welcome.is_empty():
			_on_event(net.welcome)
	var town := world.module(&"territory")
	if town:
		await meet(town)


## The ground outside the site: its tiles, and its houses without rules (no crater under them).
func meet(town: Node) -> void:
	town.tile_loaded.connect(_on_tile)
	town.tile_unloaded.connect(_forget_tile)
	await _tell_blocks(town)


func _tell_blocks(town: Node) -> void:
	var rings: Array[String] = []
	for ring: PackedFloat32Array in town.blocks():
		rings.append(Cutter.packed(ring.to_byte_array()))
	await _cutter.ask({"op": "blocks", "rings": rings})


## The process of the cutter is new (Helper): it gets the ground that it had, then all holes, craters and burrows again. The answer
## cuts the houses and the ground anew, as after the `welcome` of a server.
func _tell_again() -> void:
	var town := world.module(&"territory")
	if town:
		_tell_blocks(town)
		var ground := {"op": "ground", "grids": [], "bodies": []}
		for key: String in _tile_grids:
			var at := key.split(",")
			var grid: Dictionary = town.ground_grid(float(at[0]) + 128.0, float(at[1]) + 128.0)
			if not grid.is_empty():
				ground.grids.append({"key": key, "x0": grid.x0, "z0": grid.z0, "cell": grid.cell, "nx": grid.nx, "nz": grid.nz, "h": Cutter.packed(grid.h.to_byte_array())})
		for id: String in _tile_shapes:
			var node := _tile_shapes[id]
			var faces: PackedVector3Array = node.global_transform * (node.shape as ConcavePolygonShape3D).get_faces()
			ground.bodies.append({"id": id, "ground": int(node.get_parent().get_meta("ground")), "faces": Cutter.packed(faces.to_byte_array())})
		_gone.clear()
		if ground.grids.size() + ground.bodies.size() > 0:
			_run(ground, false)
	var holes := []
	for h in _holes:
		holes.append([h.x, h.y, h.z, h.w])
	var craters := []
	for c in _craters:
		craters.append([c.at.x, c.at.y, c.at.z, c.radius])
	_run({"op": "state", "holes": holes, "craters": craters}, false)
	for id: int in _burrows:
		var c := _burrows[id]
		if not (_held.get(id, Callable()) as Callable).is_valid():      # it is open: the new answer does not wait for `open_burrow`
			_held[id] = Callable()
		else:
			_held.erase(id)
		_run({"op": "burrow", "id": id, "at": [c.x, c.y, c.z], "r": c.w}, false)


# ---------------------------------------------------------------- for the other modules

## A blast at the game point `at`: `hole`, `crater` = the radii that the server gave (0 = none), `kind` = &"heat" (the rocket),
## &"c4", &"deep" (C4 in a hole of the dead), &"brute", &"car"; `jet` = the flight of the rocket. The pieces fly at once, the hole comes some frames later.
## Returns the kind of the ground that it dug (`KINDS`, `PIT`), else −1.
func blast(at: Vector3, hole: float, crater: float, kind: StringName, _jet := Vector3.ZERO) -> int:
	var power: float = POWER.get(kind, 1.0)
	var dug_kind := ground_kind(at, crater) if crater > 0.0 else NONE
	var house := house_at(at, hole) if hole > 0.0 else NONE
	var surface := surface_near(at)
	if kind == &"deep":
		debris.fountain(at, 1.0)
	elif dug_kind != NONE:
		debris.eject(debris.THROWN[dug_kind], at, power, crater, Vector3.UP)
	elif hole <= 0.0 and not surface.is_empty():
		debris.eject(debris.CHIPPED.get(surface.surface, debris.CHIPPED["plaster"]), at, power, 0.4 * power, surface.normal)
	if hole > 0.0:      # NONE = a detailed house of the territory: `territory` has its holes
		debris.burst(at, power, hole, houses[house].share if house != NONE else 1.0, surface.get("surface", ""), house)
	quake(at, power)
	var question := {"op": "blast", "hole": null, "crater": null}
	if hole > 0.0:
		_holes.append(Vector4(at.x, at.y, at.z, hole))
		question.hole = [at.x, at.y, at.z, hole]
	if crater > 0.0:
		var c := Vector4(at.x, at.y, at.z, crater)
		if _can_dig(c):
			question.crater = [at.x, at.y, at.z, crater]
			_ground_of(c)
		else:
			_waiting.append(c)
	if question.hole != null or question.crater != null:
		_run(question, true)
	return dug_kind


## A blast of radius `radius` at `at` digs a crater: it is near the ground and not in a house.
func digs(at: Vector3, radius: float) -> bool:
	return ground_kind(at, radius) != NONE


## For the plan of a storey with its floor at `z`: the cut of each hole 1.3 m over the floor.
func plan_marks(z: float) -> Array:
	var out := []
	for h in _holes:
		var dy := h.y - (z + 1.3)
		if absf(dy) < h.w:
			out.append({"x": h.x, "z": h.z, "r": sqrt(h.w * h.w - dy * dy), "color": Color(60 / 255.0, 20 / 255.0, 10 / 255.0, 0.45)})
	return out


## All holes and craters of the server ([x, y, z, r] each), without effects.
func set_state(holes: Array, craters: Array) -> void:
	_holes.clear()
	for h: Array in holes:
		_holes.append(Vector4(h[0], h[1], h[2], h[3]))
	_waiting.clear()
	var dig: Array = []
	for c: Array in craters:
		var v := Vector4(c[0], c[1], c[2], c[3])
		if _can_dig(v):
			dig.append(c)
		else:
			_waiting.append(v)
	if holes.is_empty() and craters.is_empty() and _craters.is_empty() and not _any_hole():
		return
	var question := {"op": "state", "holes": holes, "craters": dig}
	for c: Array in dig:
		_ground_of(Vector4(c[0], c[1], c[2], c[3]))
	_run(question, false)


## The house stands again and the craters round it go (−1 = all houses, all craters).
func restore(house := -1) -> void:
	_waiting.clear()
	if house <= 0:      # the server mends all houses together: one `rebuild` for each, the first is that of house 0
		_holes.clear()
		_in_crater = world.player != null and dug(world.player.position.x, world.player.position.z)
	_run({"op": "restore", "house": house}, false)


## The hole of the burrow `id` is made ready; the ground opens with `open_burrow`. False = the ground is not loaded there.
func prepare_burrow(id: int, at: Vector3, radius: float) -> bool:
	var c := Vector4(at.x, at.y, at.z, radius)
	if not ready_now or not _can_dig(c):
		return false
	_burrows[id] = c
	_ground_of(c)
	_run({"op": "burrow", "id": id, "at": [at.x, at.y, at.z], "r": radius}, false)
	return true


func open_burrow(id: int) -> void:
	var apply: Callable = _held.get(id, Callable())
	if apply.is_valid():
		_held.erase(id)
		apply.call()
	elif _burrows.has(id):
		_held[id] = Callable()         # its answer comes later, and waits no more


## The ground over the burrow is whole again, with the craters beside it.
func close_burrow(id: int) -> void:
	if _burrows.erase(id):
		open_burrow(id)
		_held.erase(id)
		_run({"op": "burrow", "id": id}, false)


## A point in a hole of a house, or where a balcony was.
func in_hole(at: Vector3) -> bool:
	return sdf(at) < 0.0


## Distance to the nearest hole of the houses: negative inside, at most 1 m.
func sdf(at: Vector3) -> float:
	var best := 1.0
	for h in houses:
		if not h.layers.is_empty():
			best = minf(best, _read(h, h.local(at), 0))
	return best


## The ground at (x, z) changed: what stood on it is gone.
func dug(x: float, z: float) -> bool:
	return _sample(x, z).y > 0.5


## The height of the ground at (x, z), with the craters.
func surface(x: float, z: float) -> float:
	var t := _sample(x, z)
	if t.w > -900.0:
		return t.w + t.x
	var hit := world.ray(Vector3(x, 60, z), Vector3(x, -80, z), Site.LAYER_WORLD)
	return hit.position.y if hit else 0.0


## No house over (x, z): something can lie on the ground there.
func is_free(x: float, z: float) -> bool:
	var at := Vector3(x, 0, z)
	for h in houses:
		if _inside(h, h.local(at), 0.15):
			return false
	return true


## The craters: {at, radius, bowl, kind}.
func crater_list() -> Array[Dictionary]:
	return _craters


## The faces near a point as they are now (3 points each).
func faces_near(at: Vector3, radius: float) -> PackedVector3Array:
	var pack := await _cutter.ask({"op": "faces", "at": [at.x, at.y, at.z], "r": radius})
	return pack.vec3(pack.doc.faces) if pack else PackedVector3Array()


## The break of a pane (web/src/destruction/glass.js `fracture`), null after a fault.
func fracture(question: Dictionary) -> Pack:
	question.op = "glass"
	return await _cutter.ask(question)


## The pieces of a leaf (web/src/destruction/leaf.js), null after a fault.
func leaf(question: Dictionary) -> Pack:
	question.op = "leaf"
	return await _cutter.ask(question)


## The faces of a body of a house of the territory without what the spheres `holes` took; a floor only `slab` m inside them.
func cut(faces: PackedVector3Array, holes: PackedVector4Array, slab := 0.35) -> PackedVector3Array:
	var flat := PackedFloat32Array()
	for h in holes:
		flat.append_array([h.x, h.y, h.z, h.w])
	var pack := await _cutter.ask({"op": "cut", "faces": Cutter.packed(faces.to_byte_array()), "holes": Cutter.packed(flat.to_byte_array()), "slab": slab})
	return pack.vec3(pack.doc.faces) if pack else faces


## The camera shakes: `power` 1 = a rocket at `at`.
func quake(at: Vector3, power: float) -> void:
	var d := world.player.camera.global_position.distance_to(at)
	_shake = minf(1.0, _shake + power / (1.0 + d * d / (power * 60.0)) * Options.opts.shake / 100.0)


## The kind of the ground that a blast of radius `radius` at `at` digs (the rule of terrain.js `plan`), −1 = none.
func ground_kind(at: Vector3, radius: float) -> int:
	for h in houses:
		if h.turned:
			continue
		var p := h.local(at)
		if _inside(h, p, 0.0):
			return PIT if at.y < h.street and not _inside(h, p, -0.6) else NONE
	var t := _sample(at.x, at.z)
	if t.y > 0.5 or t.x < -0.12:
		return PIT if at.y - (t.w + t.x) <= 0.32 * radius else NONE
	var from := at + Vector3(0, 1.0, 0)
	var query := PhysicsRayQueryParameters3D.create(from, at - Vector3(0, 0.32 * radius + 0.05, 0), Site.LAYER_WORLD)
	for i in 6:
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return NONE
		if hit.collider.has_meta("ground") and int(hit.collider.get_meta("ground")) < PIT:
			return int(hit.collider.get_meta("ground"))
		query.exclude = query.exclude + [hit.rid]
	return NONE


## What stands at the place of a blast: {surface, normal}, {} = the open air.
func surface_near(at: Vector3) -> Dictionary:
	var best := {}
	var near := 0.45
	for way: Vector3 in [Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3.UP]:
		var hit := world.ray(at - way * 0.05, at + way * near)
		if hit:
			near = at.distance_to(hit.position)
			best = {"surface": hit.surface, "normal": -way}
	return best


## The house whose hole field a sphere reaches, −1 = none (index.js `reaches`).
func house_at(at: Vector3, radius: float) -> int:
	for i in houses.size():
		var h := houses[i]
		var p := (h.local(at) - h.origin) / h.cell
		var r := radius / h.cell
		if p.x + r > 0 and p.y + r > 0 and p.z + r > 0 and p.x - r < h.size.x and p.y - r < h.size.y and p.z - r < h.size.z:
			if not h.turned or _row_depth(h, h.local(at)) > -radius - 2.2:
				return i
	return NONE


# ---------------------------------------------------------------- the answers of the worker

## Asks, then puts the answer into the world. `fresh`: a blast of this moment (the balconies fall).
func _run(question: Dictionary, fresh: bool) -> void:
	var began := Time.get_ticks_usec()
	var pack := await _cutter.ask(question)
	if pack == null:
		return
	stats.worker = pack.doc.ms
	var id: int = question.id if question.op == "burrow" and question.has("at") else -1
	var apply := _apply.bind(pack, question, fresh, began)
	if id >= 0 and _burrows.has(id) and not _held.has(id):
		_held[id] = apply
		return
	_held.erase(id)
	# the answers change the same squares: what waits goes first, the soil over it hides the hole
	for other: int in _held.keys():
		if _held[other].is_valid():
			_held[other].call()
			_held.erase(other)
	apply.call()


func _apply(pack: Pack, question: Dictionary, fresh: bool, began: int) -> void:
	var doc := pack.doc
	_todo.append(_apply_now.bind(pack))
	_todo.append(cutting.emit.bind(true))
	for f: Dictionary in doc.get("fields", []):
		_todo.append(_apply_field.bind(pack, f))
	for l: Dictionary in doc.get("liners", []):
		_todo.append(_apply_liner.bind(pack, l))
	for s: Dictionary in doc.get("solids", []):
		_todo.append(_apply_solid.bind(pack, s))
	for s: Dictionary in doc.get("soil", []):
		_todo.append(_apply_soil.bind(pack, s))
	for s: Dictionary in doc.get("surfaces", []):
		_todo.append(_apply_surface.bind(pack, s))
	for p: Dictionary in doc.get("plates", []):
		_todo.append(_apply_plates.bind(pack, p))
	for b: Dictionary in doc.breaks:
		_todo.append(falls.break_off.bind(pack, b))
	while pack and pack.doc.get("more", false):
		pack = await _cutter.ask({"op": "more"})
		if pack:
			for s: Dictionary in pack.doc.solids:
				_todo.append(_apply_solid.bind(pack, s))
	_todo.append(cutting.emit.bind(false))
	_todo.append(_announce.bind(question, doc, fresh, began))


func _apply_now(pack: Pack) -> void:
	var doc := pack.doc
	for i: int in doc.get("reset", []):
		var h := houses[i]
		for m: MeshInstance3D in h.pages.values():
			m.queue_free()
		h.pages.clear()
		if h.earth:
			h.earth.queue_free()
			h.earth = null
		h.earth_mesh.visible = false
		debris.clear(i)
		falls.clear(i)
		if not h.layers.is_empty():
			h.layers.clear()
			h.texture = null
			_dress(i, false)
	if doc.has("reset"):
		_craters.clear()
	for p: Dictionary in doc.get("pages", []):
		var bytes := pack.bytes(p.map)
		_pages[Vector2i(p.i, p.k)] = bytes
		_map.update_layer(Image.create_from_data(PAGE, PAGE, false, Image.FORMAT_RGBAH, bytes), int(p.layer))
		_kinds.update_layer(Image.create_from_data(PAGE, PAGE, false, Image.FORMAT_R8, pack.bytes(p.kinds)), int(p.layer))
	if doc.has("find"):
		_map.update_layer(Image.create_from_data(PAGE, PAGE, false, Image.FORMAT_RGBAH, pack.bytes(doc.find)), 0)
	var fresh: Array = doc.get("craters", [])
	if doc.get("crater") != null:
		fresh = [doc.crater]
	for c: Dictionary in fresh:
		_craters.append({"at": Vector3(c.at[0], c.at[1], c.at[2]), "radius": c.r, "bowl": c.A, "kind": int(c.kind)})
	RenderingServer.global_shader_parameter_set(&"crater_on", 0.0 if _craters.is_empty() and _burrows.is_empty() else 1.0)


func _announce(question: Dictionary, doc: Dictionary, fresh: bool, began: int) -> void:
	stats.hole = (Time.get_ticks_usec() - began) / 1000.0
	if question.op == "restore":
		_lift_player()
		restored.emit(int(question.house))
	if doc.has("reset"):
		gates.restored()
	if question.op == "state":
		for h in _holes:
			_todo.append(_tell_hole.bind(Vector3(h.x, h.y, h.z), h.w, false))
	elif fresh and not doc.get("houses", []).is_empty():
		_tell_hole(Vector3(question.hole[0], question.hole[1], question.hole[2]), float(question.hole[3]), true)
	for c: Dictionary in doc.get("craters", []) if doc.get("crater") == null else [doc.crater]:
		crater_made.emit(Vector3(c.at[0], c.at[1], c.at[2]), float(c.r), float(c.A), int(c.kind))


## The crater round the own player is gone: he stands on the ground that is there again, not in it.
func _lift_player() -> void:
	if not _in_crater:
		return
	_in_crater = false
	var player := world.player
	var at := player.position
	if player.seat or player.flies or not is_free(at.x, at.z):
		return
	var y := surface(at.x, at.z)
	if at.y < y - 0.04:
		player.place(Vector3(at.x, y + 0.02, at.z), player.yaw)


func _tell_hole(at: Vector3, radius: float, fresh: bool) -> void:
	gates.hole(at, radius, fresh)
	hole_made.emit(house_at(at, radius), at, radius)


func _apply_field(pack: Pack, f: Dictionary) -> void:
	var index := int(f.house)
	var h := houses[index]
	var bytes := pack.bytes(f.bytes)
	var from := int(f.from)
	var size := h.size.x * h.size.z * 2
	if h.layers.is_empty():
		var whole := PackedByteArray()
		whole.resize(size)
		whole.fill(255)
		h.layers.resize(h.size.y)
		h.layers.fill(whole)
		var image := Image.create_from_data(h.size.x, h.size.z, false, Image.FORMAT_RG8, whole)
		var images: Array[Image] = []
		images.resize(h.size.y)
		images.fill(image)
		h.texture = Texture2DArray.new()
		h.texture.create_from_images(images)
		_dress(index, true)
	@warning_ignore("integer_division")
	for i in bytes.size() / size:
		var layer := bytes.slice(i * size, (i + 1) * size)
		h.layers[from + i] = layer
		h.texture.update_layer(Image.create_from_data(h.size.x, h.size.z, false, Image.FORMAT_RG8, layer), from + i)


# the materials of a house know its holes, or that it has none
func _dress(index: int, on: bool) -> void:
	world.site.wear_own(index, on)
	for m: ShaderMaterial in world.site.materials_of(index):
		m.set_shader_parameter("hole_on", on)
		m.set_shader_parameter("hole_field", houses[index].texture)


func _apply_liner(pack: Pack, l: Dictionary) -> void:
	var index := int(l.house)
	var h := houses[index]
	var node: MeshInstance3D = h.pages.get(int(l.id))
	if node == null:
		node = MeshInstance3D.new()
		node.material_override = edge_material(index, l.material)
		if l.material == "rebar":
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.root.add_child(node)
		h.pages[int(l.id)] = node
	node.mesh = mesh_of(pack, l.mesh) if int(l.count) > 0 else null


## The mesh of web/src/destruction/sink.js; its `more` goes to CUSTOM1 (how holes cut it) or CUSTOM0 (its place before the fall).
static func mesh_of(pack: Pack, m: Dictionary) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pack.vec3(m.pos)
	a[Mesh.ARRAY_NORMAL] = pack.vec3(m.nor)
	a[Mesh.ARRAY_TEX_UV] = pack.vec2(m.uv)
	var flags := 0
	if int(m.extra) == 3:
		a[Mesh.ARRAY_CUSTOM0] = pack.floats(m.more)
		flags = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	else:
		a[Mesh.ARRAY_CUSTOM1] = pack.floats(m.more)
		flags = Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	return mesh


func _apply_solid(pack: Pack, s: Dictionary) -> void:
	var tile := s.id is String
	var node: CollisionShape3D = _tile_shapes.get(s.id) if tile else world.site.solids[int(s.id)]
	if not is_instance_valid(node):
		return
	var faces := pack.vec3(s.faces)
	set_faces(node, node.global_transform.affine_inverse() * faces if tile else faces, true)
	if not tile:
		solid_cut.emit(int(s.id))


## New faces for the shape of a body; no faces = no shape.
static func set_faces(node: CollisionShape3D, faces: PackedVector3Array, back := false) -> void:
	node.disabled = faces.is_empty()
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = back
	shape.set_faces(faces)
	node.shape = shape


func _apply_soil(pack: Pack, s: Dictionary) -> void:
	var faces := pack.vec3(s.faces)
	if not _soil.has(s.key):
		if faces.is_empty():
			return
		_soil[s.key] = _soil_body()
	set_faces(_soil[s.key].get_child(0), faces)


func _soil_body() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	body.collision_mask = 0
	body.set_meta("surface", "grass")
	body.set_meta("pit", true)
	body.add_child(CollisionShape3D.new())
	add_child(body)
	return body


func _apply_surface(pack: Pack, s: Dictionary) -> void:
	if s.mesh == null:
		if _surfaces.has(s.key):
			_surfaces[s.key].queue_free()
			_surfaces.erase(s.key)
		return
	if not _surfaces.has(s.key):
		var node := MeshInstance3D.new()
		node.material_override = _soil_material
		add_child(node)
		_surfaces[s.key] = node
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pack.vec3(s.mesh.pos)
	a[Mesh.ARRAY_NORMAL] = pack.vec3(s.mesh.nor)
	a[Mesh.ARRAY_INDEX] = pack.ints(s.mesh.idx)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_surfaces[s.key].mesh = mesh


func _apply_plates(pack: Pack, p: Dictionary) -> void:
	var h := houses[int(p.house)]
	if h.earth == null:
		h.earth = _soil_body()
	set_faces(h.earth.get_child(0), pack.vec3(p.faces))
	h.earth_mesh.visible = true


func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	while not _todo.is_empty():
		var one := Time.get_ticks_usec()
		var step: Callable = _todo.pop_front()
		step.call()
		if Time.get_ticks_usec() - one > stats.step:
			stats.step = Time.get_ticks_usec() - one
			stats.name = step.get_method()
		if Time.get_ticks_usec() - began > BUDGET:
			break
	stats.frame = maxi(stats.frame, Time.get_ticks_usec() - began)
	if not ready_now:
		return
	var camera := world.player.camera
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 1.6)
		camera.h_offset = (randf() - 0.5) * _shake * 0.18
		camera.v_offset = (randf() - 0.5) * _shake * 0.18
	var eye := Vector2(camera.global_position.x, camera.global_position.z)
	if _craters.size() > 60 and eye.distance_to(_eye) > EYE_STEP:
		_eye = eye
		_run({"op": "eye", "eye": [eye.x, eye.y]}, false)


## Nothing waits: all holes are in the world.
func idle() -> bool:
	return _todo.is_empty() and _cutter.idle() and gates.idle()


# ---------------------------------------------------------------- the ground of the territory

# the ground is known in the whole reach of a blast, and no crater that it touches waits before it
func _can_dig(c: Vector4) -> bool:
	for w in _waiting:
		if Vector2(w.x - c.x, w.z - c.z).length() < _reach(w.w) + _reach(c.w):
			return false
	var r := _reach(c.w)
	if SITE.encloses(Rect2(c.x - r, c.z - r, 2 * r, 2 * r)):
		return true
	var town := world.module(&"territory")
	if town == null:
		return false
	for dx: float in [-r, r]:
		for dz: float in [-r, r]:
			if not SITE.has_point(Vector2(c.x + dx, c.z + dz)) and town.ground_grid(c.x + dx, c.z + dz).is_empty():
				return false
	return true


static func _reach(radius: float) -> float:
	return 2.6 * radius + 1.5


## The worker gets the ground of the tiles round a crater that it does not know yet.
func _ground_of(c: Vector4) -> void:
	var r := _reach(c.w) + 4.0
	if SITE.encloses(Rect2(c.x - r, c.z - r, 2 * r, 2 * r)):
		return
	var town := world.module(&"territory")
	var ground := {"op": "ground", "grids": [], "bodies": [], "gone": _gone.duplicate()}
	_gone.clear()
	for dx: float in [-r, 0.0, r]:
		for dz: float in [-r, 0.0, r]:
			var grid: Dictionary = town.ground_grid(c.x + dx, c.z + dz)
			var key := "%d,%d" % [grid.get("x0", 0), grid.get("z0", 0)]
			if grid.is_empty() or _tile_grids.has(key):
				continue
			_tile_grids[key] = true
			ground.grids.append({"key": key, "x0": grid.x0, "z0": grid.z0, "cell": grid.cell, "nx": grid.nx, "nz": grid.nz, "h": Cutter.packed(grid.h.to_byte_array())})
	_bodies_in(Rect2(c.x - r, c.z - r, 2 * r, 2 * r), ground)
	if ground.grids.size() + ground.bodies.size() + ground.gone.size() > 0:
		_run(ground, false)


func _bodies_in(rect: Rect2, ground: Dictionary) -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(rect.size.x, 200, rect.size.y)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform.origin = Vector3(rect.get_center().x, 0, rect.get_center().y)
	q.collision_mask = Site.LAYER_WORLD
	# each face that is met counts as a hit: one large body can use up the list, so the next query leaves out what is found
	var found: Dictionary[Node3D, RID] = {}
	while true:
		var hits := get_world_3d().direct_space_state.intersect_shape(q, HITS)
		for hit in hits:
			found[hit.collider] = hit.rid
		if hits.size() < HITS:
			break
		q.exclude = found.values()
	for body in found:
		if not body.has_meta("ground") or not body.has_meta("tile"):
			continue
		var id := "t%d" % body.get_instance_id()
		var node := body.get_child(0) as CollisionShape3D
		if _tile_shapes.has(id) or node == null or not node.shape is ConcavePolygonShape3D:
			continue
		_tile_shapes[id] = node
		body.tree_exiting.connect(func() -> void:
			_tile_shapes.erase(id)
			_gone.append(id))
		var faces: PackedVector3Array = node.global_transform * (node.shape as ConcavePolygonShape3D).get_faces()
		ground.bodies.append({"id": id, "ground": int(body.get_meta("ground")), "faces": Cutter.packed(faces.to_byte_array())})


## A tile came: its craters, those that waited and those that it had before.
func _on_tile(_key: String, rect: Rect2) -> void:
	for c in _craters:
		var at := Vector2(c.at.x, c.at.z)
		if rect.grow(_reach(c.radius)).has_point(at):
			_ground_of(Vector4(c.at.x, c.at.y, c.at.z, c.radius))
	for c: Vector4 in _burrows.values():
		if rect.grow(_reach(c.w)).has_point(Vector2(c.x, c.z)):
			_ground_of(c)
	var list := _waiting
	_waiting = []
	for c in list:
		if not _can_dig(c):
			_waiting.append(c)
			continue
		_ground_of(c)
		_run({"op": "craters", "list": [[c.x, c.y, c.z, c.w]]}, false)


func _forget_tile(_key: String) -> void:
	var left: Array[String] = []
	var town := world.module(&"territory")
	for key: String in _tile_grids.keys():
		var at := key.split(",")
		if town.ground_grid(float(at[0]) + 128.0, float(at[1]) + 128.0).is_empty():
			left.append(key)
			_tile_grids.erase(key)
	if not left.is_empty():
		_run({"op": "ground", "left": left, "gone": _gone.duplicate()}, false)
		_gone.clear()


# ---------------------------------------------------------------- the server

func _on_event(event: Dictionary) -> void:
	match event.get("t", ""):
		"welcome":
			set_state(event.get("holes", []), event.get("craters", []))
		"rebuild":
			restore(int(event.h))


func _any_hole() -> bool:
	for h in houses:
		if not h.layers.is_empty():
			return true
	return false


# ---------------------------------------------------------------- the houses and the maps

func _make_house(pack: Pack, index: int, d: Dictionary) -> void:
	var h := House.new()
	h.rules = pack.bytes(d.rules).to_vector4_array()
	h.rules.resize(64)
	h.at = Vector3(d.at[0], d.at[1], d.at[2])
	h.turn = Basis(Vector3.UP, d.yaw)
	h.turned = d.turned
	h.street = d.at[1] + d.ground
	h.out = d.out
	h.brick = d.brick
	h.wood = d.wood
	h.slab = d.slab
	h.share = d.share
	h.origin = Vector3(d.field.min[0], d.field.min[1], d.field.min[2])
	h.size = Vector3i(d.field.n[0], d.field.n[1], d.field.n[2])
	h.cell = d.field.cell
	h.root = Node3D.new()
	h.root.transform = Transform3D(h.turn, h.at)
	add_child(h.root)
	houses.append(h)
	for m: ShaderMaterial in world.site.materials_of(index):
		_give_rules(m, h)
	h.earth_mesh = MeshInstance3D.new()
	h.earth_mesh.visible = false
	add_child(h.earth_mesh)
	var faces := pack.vec3(d.plates)
	if not faces.is_empty():
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = faces
		var normals := PackedVector3Array()
		normals.resize(faces.size())
		for i in range(0, faces.size(), 3):
			var n := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
			normals[i] = n
			normals[i + 1] = n
			normals[i + 2] = n
		a[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		h.earth_mesh.mesh = mesh
		h.earth_mesh.material_override = _soil_material.duplicate()
		h.earth_mesh.material_override.set_shader_parameter("plate", true)


## The material `m` (site.material) knows the rules and the holes of house `index`.
func give_rules(m: ShaderMaterial, index: int) -> void:
	_give_rules(m, houses[index])


## Draws a grain with each material before the eye for a moment: the browser compiles their shaders now and not at the first blast.
func warm_up() -> void:
	await warm([_soil_material])


func warm(materials: Array) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0, 0.001, 0), Vector3(0.001, 0, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var nodes: Array[Node] = []
	var seen: Dictionary[Shader, bool] = {}
	for m: ShaderMaterial in materials:
		if seen.has(m.shader):
			continue
		seen[m.shader] = true
		for at in Shaders.places(world.player.camera):
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.material_override = m
			add_child(node)
			node.global_position = at
			nodes.append(node)
	await Shaders.settle(get_tree())
	for node in nodes:
		node.queue_free()


func _give_rules(m: ShaderMaterial, h: House) -> void:
	m.set_shader_parameter("hole_rule", h.rules)
	m.set_shader_parameter("hole_slab", 0.0 if h.turned else -0.35)
	m.set_shader_parameter("hole_on", not h.layers.is_empty())
	m.set_shader_parameter("hole_field", h.texture)


## The material of the broken edges: "brick", "concrete", "wood", "slab", "rebar".
func edge_material(index: int, edge: String) -> ShaderMaterial:
	var h := houses[index]
	if not h.materials.has(edge):
		var titles := {"brick": h.brick, "concrete": "k16_concrete", "wood": h.wood, "slab": h.slab if h.slab else "k16_concrete"}
		var title: String = titles.get(edge, "rebar")
		if not world.site.has_material(title):
			title = "k16_brick" if edge == "brick" else "k16_concrete"
		if edge == "rebar":
			world.site.define("rebar", Color(0.0704, 0.0331, 0.0194), 0.62, 0.55)
			h.materials[edge] = world.site.material("rebar", -1, Site.Role.LOOSE)
		else:
			var m := world.site.material(title, index)      # the shader of the walls: nothing to compile at the first hole
			m.set_shader_parameter("hole_edge", _edge(h, edge == "slab"))
			_shade(m, {"brick": 0.8, "concrete": 0.55, "wood": 0.75, "slab": 0.8 if h.slab else 0.55}[edge])
			_give_rules(m, h)
			h.materials[edge] = m
	return h.materials[edge]


static func _edge(h: House, slab: bool) -> Vector3:
	return Vector3((0.0 if h.turned else -0.35) - 0.06 if slab else -0.06, -0.06, 0.7)


static func _shade(m: ShaderMaterial, by: float) -> void:
	var c: Color = m.get_shader_parameter("albedo")
	var l := c.srgb_to_linear()
	m.set_shader_parameter("albedo", Color(l.r * by, l.g * by, l.b * by, l.a).linear_to_srgb())


## The material of a part of a balcony that fell: `holes` = those that it took with it.
func fallen_material(index: int, part: String, holes: Array) -> ShaderMaterial:
	if part == "rebar":
		return edge_material(index, "rebar")
	var h := houses[index]
	var key := "fallen_%s" % part
	if not h.materials.has(key):
		var title: String = {"concrete": "k16_concrete", "liner": "k16_concrete", "screen": "k16_screen", "metal": "k16_metal_dark"}[part]
		var m := world.site.material(title, index, Site.Role.FALLEN)
		if part == "liner":
			_shade(m, 0.55)
			m.set_shader_parameter("hole_edge", _edge(h, true))
		_give_rules(m, h)
		h.materials[key] = m
	var own: ShaderMaterial = h.materials[key].duplicate()
	var list := PackedVector4Array()
	for q: Array in holes:
		list.append(Vector4(q[0], q[1], q[2], q[3]))
	list.resize(16)
	own.set_shader_parameter("fall_holes", list)
	return own


func _make_maps() -> void:
	var empty := Image.create_empty(PAGE, PAGE, false, Image.FORMAT_RGBAH)
	var plain := Image.create_empty(PAGE, PAGE, false, Image.FORMAT_R8)
	var a: Array[Image] = []
	a.resize(LAYERS)
	a.fill(empty)
	_map = Texture2DArray.new()
	_map.create_from_images(a)
	a.fill(plain)
	_kinds = Texture2DArray.new()
	_kinds.create_from_images(a)
	RenderingServer.global_shader_parameter_set(&"crater_map", _map.get_rid())
	_soil_material = ShaderMaterial.new()
	_soil_material.shader = preload("res://destruction/soil.gdshader")
	_soil_material.set_shader_parameter("kinds", _kinds)
	for kind in SOIL_MAPS:
		var none: Array[Image] = []
		for i in SOIL.size():
			none.append(Image.create_empty(SOIL_SIDE, SOIL_SIDE, true, Image.FORMAT_RGB8))
		_soil_maps[kind] = Texture2DArray.new()
		_soil_maps[kind].create_from_images(none)
		_soil_material.set_shader_parameter(SOIL_MAPS[kind], _soil_maps[kind])
	_load_soil()


# The pictures of the layers of the soil come later, one layer in a frame; flat colours until then. All at once stopped the picture for 130 ms.
func _load_soil() -> void:
	await Files.turn(&"soil")
	await _read_soil()
	Files.over(&"soil")


## In a page a worker opens the picture: here it was 20 ms of one frame, and the levels 5 ms of another one.
func _soil_picture(path: String) -> Image:
	if OS.has_feature("web"):
		var bytes := await Files.fetch(path, Files.PICTURE)
		return Image.create_from_data(SOIL_SIDE, SOIL_SIDE, true, Image.FORMAT_RGB8, bytes) if bytes else null
	var image := Image.new()
	if image.load_jpg_from_buffer(await Files.fetch(path)) != OK:
		return null
	image.convert(Image.FORMAT_RGB8)
	image.generate_mipmaps()
	return image


func _read_soil() -> void:
	for kind: String in SOIL_MAPS:
		for i in SOIL.size():
			var image := await _soil_picture("models/soil/%s_%s_1k.jpg" % [SOIL[i], kind])
			if image == null:
				return
			await get_tree().process_frame
			_soil_maps[kind].update_layer(image, i)
	for m: ShaderMaterial in [_soil_material] + houses.map(func(h: House) -> Material: return h.earth_mesh.material_override):
		if m:
			m.set_shader_parameter("textured", true)


# ---------------------------------------------------------------- numbers of the maps

# the crater map at a game point: surface − base, changed, thrown soil, base (−1000 = no page)
func _sample(x: float, z: float) -> Vector4:
	var t := (Vector2(x, z) + Vector2(100, 92)) * 4.0
	var page := Vector2i(floori(t.x / 64.0), floori(t.y / 64.0))
	if not _pages.has(page):
		return Vector4(0, 0, 0, -1000)
	var bytes := _pages[page]
	var p := t - Vector2(page) * 64.0 + Vector2(0.5, 0.5)
	var i := int(p.x)
	var k := int(p.y)
	var out := Vector4.ZERO
	for q: Array in [[0, 0, (1.0 - p.x + i) * (1.0 - p.y + k)], [1, 0, (p.x - i) * (1.0 - p.y + k)], [0, 1, (1.0 - p.x + i) * (p.y - k)], [1, 1, (p.x - i) * (p.y - k)]]:
		var a := ((k + int(q[1])) * PAGE + i + int(q[0])) * 8
		out += Vector4(bytes.decode_half(a), bytes.decode_half(a + 2), bytes.decode_half(a + 4), bytes.decode_half(a + 6)) * float(q[2])
	return out


# channel `ch` of the field of a house at a point of its frame (web/src/destruction/field.js `read`)
func _read(h: House, p: Vector3, ch: int) -> float:
	var g := (p - h.origin) / h.cell
	if g.x < 0 or g.y < 0 or g.z < 0 or g.x > h.size.x or g.y > h.size.y or g.z > h.size.z:
		return 1.0
	var f := (g - Vector3.ONE * 0.5).clamp(Vector3.ZERO, Vector3(h.size) - Vector3.ONE * 1.001)
	var i := Vector3i(f)
	var t := f - Vector3(i)
	var a := (i.z * h.size.x + i.x) * 2 + ch
	var row := h.size.x * 2
	var out: Array[float] = []
	for j in 2:
		var l := h.layers[i.y + j]
		out.append(lerpf(lerpf(l[a], l[a + 2], t.x), lerpf(l[a + row], l[a + row + 2], t.x), t.z))
	return lerpf(out[0], out[1], t.y) / 127.5 - 1.0


# a point of the frame of the house inside its outer wall faces, `pad` m wider
func _inside(h: House, p: Vector3, pad: float) -> bool:
	if h.turned:
		return _row_depth(h, p) > -pad
	for r: Array in h.out:
		if p.x > r[0] - pad and p.x < r[2] + pad and p.z > r[1] - pad and p.z < r[3] + pad:
			return true
	return false


# how deep a point is in the turned rows (garages, the quarter)
func _row_depth(h: House, p: Vector3) -> float:
	var best := -INF
	for i in int(h.rules[2].x):
		var a := h.rules[5 + 2 * i]
		var s := h.rules[6 + 2 * i]
		var d := Vector2(p.x - a.x, p.z - a.y)
		var u := d.x * a.z + d.y * a.w
		var w := d.x * a.w - d.y * a.z
		best = maxf(best, minf(minf(u, s.x - u), minf(w, s.y - w)))
	return best
