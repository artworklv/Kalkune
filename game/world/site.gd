class_name Site
extends Node3D
## The site: 8 houses, the garages, the yard, the quarter. web/src/site.js joined their meshes; here they get their
## materials, their collision and their doors. A door has the number that the server uses.

## The player used a door: its new target angle, for the server.
signal used(index: int, angle: float)

## The parts of `build` for the loading bar: where the pictures, the meshes, the shadow meshes, the bodies and the lawn end. From the times of a start.
const STAGES: Array[float] = [0.0, 0.38, 0.68, 0.77, 0.99, 1.0]
const TURN := 2.6            ## rad/s: a leaf
const ROWS := 4              ## of `parts` (site.gdshaderinc)
const WAVES: Array[String] = ["k16_gar_slate", "k16_gar_slate_dark", "k16_gar_slate_brown", "k16_gar_zinc", "k16_gar_white", "k16_gar_blue", "k16_gar_maroon"]      ## corrugated roofs
const INSIDE := "k16_furn_"      ## the materials of the furniture in the flats
const SMALL_FAR := 300.0      ## m: what is smaller than a pixel in all its parts (`farForm` of web/src/site.js) ends here
const INSIDE_FAR := 250.0     ## m: nobody sees the furniture behind the windows from here on, without a sight that magnifies
const QUARTER := 7           ## the house of the quarter at Jubilejas iela
const LAYER_WORLD := 1
const SEEN_OUTSIDE := 1 << 16          ## visual layer: things that a lamp with a shadow leaves out, the shader has all of its light (NO_REAL_LAMPS)
const LAYER_DOORS := 2
const LAYER_PANES := 4
## The colour (linear) of what a blast throws over the ground of each kind (web/src/destruction/ground.js TONES).
const TONES: Array[Vector3] = [Vector3(0.062, 0.044, 0.031), Vector3(0.15, 0.137, 0.12), Vector3(0.27, 0.222, 0.16), Vector3(0.3, 0.262, 0.21),
	Vector3(0.36, 0.335, 0.3), Vector3(0.16, 0.145, 0.125), Vector3(0.3, 0.235, 0.15)]

## What a material belongs to (site.gdshaderinc `role`): the house, leaves and panes, plants and manholes, things that nothing
## cuts, the shards of a pane, a balcony that fell.
enum Role { STATIC, PART, PROP, LOOSE, SHARDS, FALLEN }

class Door:
	var index: int
	var title: String         ## its name in the model
	var house: int
	var kind: String
	var hatch: bool           ## turns about the local x axis (a lid, an up-and-over gate)
	var fixed: bool
	var open_angle: float
	var closed: Transform3D
	var axis: Vector3
	var box: AABB
	var angle := 0.0
	var target := 0.0
	var gone := false
	var veiled := false       ## its pieces are drawn in its place (zombies/door_view.gd)
	var steel := false
	var blows := 0            ## that it stands (web/src/doorKinds.js), 0 = the dead do not touch it
	var body: StaticBody3D

	func pose() -> Transform3D:
		return Transform3D(Basis(axis, angle) * closed.basis, closed.origin)

## The textures that the materials of the territory have too (`k16_share`): name -> [image, normal image]. `territory` empties it.
const SHARED: Array[String] = ["k16_asphalt", "k16_ceiling", "k16_curb", "k16_dirt", "k16_door_planks", "k16_grass", "k16_linoleum", "k16_porch", "k16_wallpaper", "k16_wt_mesh"]

var doors: Array[Door] = []
## The leaves of a gate turn together: the number of a leaf -> [[number, its angle when it is open], …] (module `garages`).
var gates: Dictionary[int, Array] = {}
var shared_images: Dictionary[String, Array] = {}
## The height of the ground on a net: x0, z0, cell, nx, nz (m), h.
var ground: Dictionary
var ground_heights: PackedFloat32Array
var classes: Array
var lawn: Array[Dictionary] = []      ## the triangles with grass {material, faces, colors}, and what stands on them {block, faces} (plants)
var dress := Callable()              ## the module `environment`: the weather and the options of each new material
var moved: Dictionary[int, bool] = {}      ## the doors that turned since the module audio looked; true = at once, without a sound
## The collision: the shape of each body, in the order of `collision` of site.js (module `destruction` cuts them).
var solids: Array[CollisionShape3D] = []
var _sources: Dictionary[String, Dictionary] = {}      ## the materials of site.js by name
var _textures: Array[ImageTexture] = []
var _of_house: Dictionary[int, Array] = {}             ## house -> its ShaderMaterials
var _image: Image
var _parts: ImageTexture
## For the materials without moving parts. A sampler without a texture gets the white one of the engine, and `orm_map` has it too, with another filter:
## the engine changed the filter 2 times for each draw call, 13,000 calls of WebGL in a frame.
var _no_parts := ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RGBA8))
var _moving: Dictionary[int, Door] = {}
var _changed := false
var _slots: Array[int] = []                            ## free places of `parts` (take_slots)
var _pieces: Dictionary[String, ShaderMaterial] = {}   ## for the pieces of doors: name|house
var _shaders: Dictionary[String, Shader] = {}
var _ends: Dictionary[MeshInstance3D, float] = {}      ## what is not drawn from so many m on, without a sight that magnifies
var sight := false             ## somebody looks through a sight that magnifies, or through the binoculars
var _wardrobe: Dictionary[int, Array] = {}             ## house -> [mesh, material of all whole houses, material of this house]
var _code := FileAccess.get_file_as_string("res://world/site.gdshaderinc")


## `pack`: the answer of buildSite. Waits a frame now and then: the page must answer. `told` gets the part 0..1 that is built.
func build(pack: Pack, told := Callable()) -> void:
	classes = pack.doc.classes
	var doc := pack.doc
	var step := func(stage: int, made: int, of: int) -> void:
		if told.is_valid():
			told.call(lerpf(STAGES[stage], STAGES[stage + 1], float(made) / maxi(1, of)))
	await _build_doors(pack.doc.doors)
	ground = pack.doc.ground
	ground_heights = pack.floats(ground.h)
	var keep: Dictionary[int, Image] = {}
	for m: Dictionary in pack.doc.materials:
		if m.name in SHARED:
			for t: Variant in [m.map, m.normal]:
				if t != null:
					keep[int(t.image)] = null
	for entry: Dictionary in pack.doc.images:
		var image := pack.image(entry)
		if keep.has(_textures.size()):
			keep[_textures.size()] = image
		_textures.append(ImageTexture.create_from_image(image))
		step.call(0, _textures.size(), doc.images.size())
		await Pace.rest(get_tree())
	for m: Dictionary in pack.doc.materials:
		if m.name in SHARED:
			shared_images[m.name] = [keep.get(int(m.map.image)) if m.map != null else null, keep.get(int(m.normal.image)) if m.normal != null else null]
	var materials: Dictionary[String, ShaderMaterial] = {}
	for m: Dictionary in pack.doc.materials:
		_sources[m.name] = m
	for i in pack.doc.batches.size():
		var b: Dictionary = pack.doc.batches[i]
		var m: Dictionary = pack.doc.materials[int(b.material)]
		var own: Array[ShaderMaterial] = []
		for house: int in [-1, int(b.house)] if b.house >= 0 else [-1]:
			var quarter := int(b.house) == QUARTER      # its lamps are in the shader only there
			var worn: bool = m.name == "k16_asphalt" and b.painted      # the drives, not the pads of the houses
			var key := "%s|%s|%d|%s|%s" % [m.name, b.kind, house, quarter, worn]
			if not materials.has(key):
				materials[key] = material(m.name, house, {"part": Role.PART, "prop": Role.PROP}.get(b.kind, Role.STATIC))
				materials[key].set_shader_parameter("lamp_places", 1 if quarter else 0)
				materials[key].set_shader_parameter("drive_on", worn)
			own.append(materials[key])
		var node := MeshInstance3D.new()
		node.name = "%s_%s_%d" % [b.section, b.kind, i]
		node.set_meta(&"part", "%d|%s" % [int(b.house), "" if b.get("whole", false) else b.section])      # core/occlusion.gd
		node.mesh = _mesh(pack, b)
		node.material_override = own[0]
		if own.size() > 1:
			if not _wardrobe.has(int(b.house)):
				_wardrobe[int(b.house)] = []
			_wardrobe[int(b.house)].append([node, own[0], own[1]])
		if m.name.begins_with(INSIDE):
			node.visibility_range_end = INSIDE_FAR
			_ends[node] = INSIDE_FAR
		elif b.get("small", false):
			node.visibility_range_end = SMALL_FAR
			_ends[node] = SMALL_FAR
		if m.alpha != "MASK":      # `casters` below
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		step.call(1, i + 1, doc.batches.size())
		await Pace.rest(get_tree())
	define("k16_shadow", Color.WHITE, 1.0)
	var made := 0
	for c: Dictionary in pack.doc.casters:
		var node := MeshInstance3D.new()
		node.name = "%s_%s_shadow" % [c.section, c.kind]
		node.mesh = _mesh(pack, c)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var own: Array[ShaderMaterial] = []
		for house: int in [-1, int(c.house)] if c.house >= 0 else [-1]:
			var key := "shadow|%s|%d|%s" % [c.kind, house, c.both]
			if not materials.has(key):
				materials[key] = material("k16_shadow", house, Role.PART if c.kind == "part" else Role.STATIC, c.both)
			own.append(materials[key])
		node.material_override = own[0]
		if own.size() > 1:
			_wardrobe.get_or_add(int(c.house), []).append([node, own[0], own[1]])
		add_child(node)
		made += 1
		step.call(2, made, doc.casters.size())
		await Pace.rest(get_tree())
	made = 0
	for c: Dictionary in pack.doc.collision:
		_solid(pack, c)
		made += 1
		if solids.size() % 64 == 0:
			step.call(3, made, doc.collision.size())
			await Pace.rest(get_tree())
	made = 0
	for l: Dictionary in pack.doc.lawn:
		l.faces = pack.vec3(l.faces)
		if l.has("colors"):
			l.colors = pack.colors(l.colors)
		lawn.append(l)
		made += 1
		step.call(4, made, doc.lawn.size())
		await Pace.rest(get_tree())

## `on` = somebody looks through a sight that magnifies.
func set_sight(on: bool) -> void:
	if on == sight:
		return
	sight = on
	for node in _ends:
		node.visibility_range_end = 0.0 if on else _ends[node]


func _mesh(pack: Pack, b: Dictionary) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pack.vec3(b.pos)
	a[Mesh.ARRAY_NORMAL] = pack.vec3(b.nor)
	if b.has("uv"):
		a[Mesh.ARRAY_TEX_UV] = pack.vec2(b.uv)
	a[Mesh.ARRAY_INDEX] = pack.ints(b.idx)
	if b.has("col"):      # not the casters of the shadow
		a[Mesh.ARRAY_COLOR] = pack.colors(b.col)
	a[Mesh.ARRAY_CUSTOM1] = pack.floats(b.cut)
	var flags := Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT      # one form for all: another one is one more pipeline of each shader
	var lods := {}
	for l: Array in b.get("lods", []):
		lods[float(l[0])] = pack.ints(l[1])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods, flags)
	if b.kind == "part":
		mesh.custom_aabb = mesh.get_aabb().grow(1.6)      # an open leaf
	return mesh


func has_material(title: String) -> bool:
	return _sources.has(title)


## The materials of a house (−1 = the yard): module `destruction` gives them its holes.
func materials_of(house: int) -> Array:
	return _of_house.get(house, [])


## A material without a picture, for `material`. `color` is linear.
func define(title: String, color: Color, rough: float, metal := 0.0) -> void:
	_sources[title] = {"name": title, "color": [color.r, color.g, color.b, 1.0], "rough": rough, "metal": metal, "cutoff": 0.5, "map": null, "orm": null,
		"normal": null, "alpha": "OPAQUE", "both": false, "ground": null}


## A new material with the look of `title` (site.js) for house `house` (−1 = the yard: no hole cuts it). `both`: the two sides of a
## face show. Few codes of the shader: the browser needs about a second for each at the first visit.
func material(title: String, house: int, role := Role.STATIC, both := false) -> ShaderMaterial:
	var m := _sources[title]
	# `k16_share`: the textures of another material in the colour `k16_tint`
	var source: Dictionary = _sources.get(m.get("k16_share", ""), m)
	var head := "shader_type spatial;\n"
	head += "render_mode specular_occlusion_disabled%s;\n" % (", cull_disabled" if m.both or both or m.alpha == "MASK" else "")
	if m.alpha != "OPAQUE":
		head += "#define %s\n" % m.alpha
	var out := ShaderMaterial.new()
	out.resource_name = m.name
	if not _shaders.has(head):
		var shader := Shader.new()
		shader.code = head + _code
		_shaders[head] = shader
	out.shader = _shaders[head]
	out.set_shader_parameter("role", role)
	if m.alpha == "MASK":
		out.set_shader_parameter("one_side", not (m.both or both))
	var color: Array = m.color
	if m.has("k16_tint"):
		color = [m.k16_tint[0], m.k16_tint[1], m.k16_tint[2], color[3]]
	out.set_shader_parameter("albedo", Color(color[0], color[1], color[2], color[3]).linear_to_srgb())
	out.set_shader_parameter("rough", m.rough)
	out.set_shader_parameter("metal", m.metal)
	out.set_shader_parameter("cutoff", m.cutoff)
	if source.map != null:
		out.set_shader_parameter("pixels", source.map.nearest)
		out.set_shader_parameter("texels", source.map.texels)
		out.set_shader_parameter("albedo_map", _textures[int(source.map.image)])
	if source.orm != null:
		out.set_shader_parameter("orm_map", _textures[int(source.orm.image)])
	if source.normal != null:
		out.set_shader_parameter("relief_on", true)
		out.set_shader_parameter("normal_map", _textures[int(source.normal.image)])
		out.set_shader_parameter("normal_scale", source.normal.scale)
		out.set_shader_parameter("packed_rough", bool(source.get("k16_nr", false)))
	out.set_shader_parameter("waves", WAVES.has(m.name))
	out.set_shader_parameter("lamp_places", 1 if house == QUARTER else 0)
	out.set_shader_parameter("crater_tone", TONES[int(m.ground)] if m.ground != null and int(m.ground) < TONES.size() else TONES[0])
	out.set_shader_parameter("parts", _parts if role == Role.PART else _no_parts)
	adopt(out, house)
	if dress.is_valid():
		dress.call(out)
	return out


## A material of another module on a thing of house `house`: the holes cut it too. It needs `#define HOUSE` and holed().
func adopt(material: ShaderMaterial, house: int) -> void:
	if not _of_house.has(house):
		_of_house[house] = []
	_of_house[house].append(material)


## The option `ssr`: the puddles of a material show what is near them. Only ground that stays where it is: the code of a mirror has
## no picture `parts`, so it cannot turn a leaf or place a shard (site.gdshaderinc).
func set_mirror(material: ShaderMaterial, on: bool) -> void:
	var code := material.shader.code.replace("#define MIRROR\n", "").replace(", depth_draw_always;", ";")
	if on and int(material.get_shader_parameter("role")) == Role.STATIC:
		var end := code.find(";\n", code.find("render_mode"))
		code = code.insert(end + 2, "#define MIRROR\n").insert(end, ", depth_draw_always")
	var head := code.trim_suffix(_code)
	if not _shaders.has(head):
		var shader := Shader.new()
		shader.code = code
		_shaders[head] = shader
	material.shader = _shaders[head]


## All materials of the site: the yard, the shared ones and those of each house.
func materials() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for list: Array in _of_house.values():
		out.append_array(list)
	return out


## House `house` gets its own materials, which can have holes, or again those that all whole houses share: a frame then changes
## the material half as often.
func wear_own(house: int, own: bool) -> void:
	for entry: Array in _wardrobe.get(house, []):
		var node: MeshInstance3D = entry[0]
		node.material_override = entry[2] if own else entry[1]


## A small part of a section with one surface class: the meta `surface` of the body; `ground` = the kind of the ground (ground.js).
func _solid(pack: Pack, c: Dictionary) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(pack.vec3(c.faces))
	var node := CollisionShape3D.new()
	node.shape = shape
	var body := StaticBody3D.new()
	body.name = "solid_%d" % solids.size()
	solids.append(node)
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	body.set_meta("surface", classes[int(c.surface)])
	body.set_meta("house", int(c.house))
	if c.get("veil", false):
		body.set_meta("see_through", true)
	if c.get("hides", false):
		body.set_meta("hides", true)      # core/occluders.gd
	if c.ground != null:
		body.set_meta("ground", int(c.ground))
	body.add_child(node)
	add_child(body)


func _build_doors(list: Array) -> void:
	_image = Image.create_empty(maxi(4096, list.size()), ROWS, false, Image.FORMAT_RGBAF)
	_parts = ImageTexture.create_from_image(_image)
	for i in list.size():
		var d: Dictionary = list[i]
		var door := Door.new()
		door.index = i
		door.title = d.name
		door.house = int(d.house)
		door.kind = d.kind
		door.hatch = d.kind == "hatch" or d.kind == "lift"
		door.fixed = d.fixed
		door.open_angle = d.open
		door.steel = d.steel
		door.blows = int(d.blows)
		door.closed = Transform3D(Basis(Quaternion(d.quat[0], d.quat[1], d.quat[2], d.quat[3]).normalized()), Vector3(d.at[0], d.at[1], d.at[2]))
		door.axis = door.closed.basis.x if door.hatch else Vector3.UP
		var lo := Vector3(d.box[0][0], d.box[0][1], d.box[0][2])
		door.box = AABB(lo, Vector3(d.box[1][0], d.box[1][1], d.box[1][2]) - lo)
		var shape := BoxShape3D.new()
		shape.size = door.box.size.max(Vector3.ONE * 0.02)
		var node := CollisionShape3D.new()
		node.shape = shape
		node.position = door.box.get_center()
		door.body = StaticBody3D.new()
		door.body.name = "door_%d" % i
		door.body.collision_layer = LAYER_DOORS
		door.body.collision_mask = 0
		door.body.transform = door.closed
		door.body.set_meta("door", i)
		door.body.add_child(node)
		add_child(door.body)
		doors.append(door)
		_write(door)
		if i % 512 == 511:
			await get_tree().process_frame
	_parts.update(_image)


func _write(door: Door) -> void:
	var at := door.closed.origin
	_image.set_pixel(door.index, 0, Color(at.x, at.y, at.z, door.angle))
	_image.set_pixel(door.index, 1, Color(door.axis.x, door.axis.y, door.axis.z, 1.0 if door.gone or door.veiled else 0.0))
	_image.set_pixel(door.index, 3, Color(0, 0, 0, 0))


## The pane `index` is whole or gone.
func show_pane(index: int, on: bool) -> void:
	_image.set_pixel(index, 2, Color(0.0 if on else 1.0, 0, 0, 0))
	_changed = true


## The leaf is gone from its frame (a gate that a blast tore off, a door in a hole), or hangs there again.
func show_leaf(index: int, on: bool) -> void:
	var door := doors[index]
	door.gone = not on
	door.body.collision_layer = LAYER_DOORS if on else 0
	if on:
		_moving[index] = door
	_write(door)
	_changed = true


## The leaf is not drawn: its pieces are.
func veil(index: int, on: bool) -> void:
	var door := doors[index]
	if door.veiled != on:
		door.veiled = on
		_write(door)
		_changed = true


## `count` free places in a row of the texture `parts`, for pieces that move alone; −1 = there are no more.
func take_slots(count: int) -> int:
	if _slots.is_empty():
		for i in range(doors.size(), mini(_image.get_width(), 4095) - count + 1, count):      # a vertex has 12 bits for its number
			_slots.append(i)
		_slots.reverse()
	return _slots.pop_back() if _slots.size() > 1 else -1


func free_slots(first: int, count: int) -> void:
	for i in count:
		_image.set_pixel(first + i, 1, Color(0, 1, 0, 1))
	_slots.append(first)
	_changed = true


## The piece of the place `slot` goes the way `to` in the world; `about` = a point near it.
func place_slot(slot: int, about: Vector3, to: Transform3D) -> void:
	var turned := Quaternion(to.basis.orthonormalized())
	var axis := turned.get_axis() if turned.get_angle() > 1e-5 else Vector3.UP
	var off := to * about - about
	_image.set_pixel(slot, 0, Color(about.x, about.y, about.z, turned.get_angle()))
	_image.set_pixel(slot, 1, Color(axis.x, axis.y, axis.z, 0.0))
	_image.set_pixel(slot, 3, Color(off.x, off.y, off.z, 0.0))
	_changed = true


## A mesh of pieces from the worker, in the form of the doors.
func piece_mesh(pack: Pack, m: Dictionary) -> ArrayMesh:
	m.kind = "part"
	var mesh := _mesh(pack, m)
	mesh.custom_aabb = mesh.get_aabb().grow(2.4)      # they fall into the room
	return mesh


func piece_material(title: String, house: int) -> ShaderMaterial:
	var key := "%s|%d" % [title, house]
	if not _pieces.has(key):
		_pieces[key] = material(title, house, Role.PART)
	return _pieces[key]


## A leaf that a blast tore off flies or lies at `pose` (its frame, not its middle); it hangs again after `show_leaf(index, true)`.
func place_leaf(index: int, pose: Transform3D) -> void:
	var door := doors[index]
	var turned := Quaternion(pose.basis.orthonormalized() * door.closed.basis.inverse())
	var axis := turned.get_axis() if turned.get_angle() > 0.001 else Vector3.UP
	var off := pose.origin - door.closed.origin
	_image.set_pixel(index, 0, Color(door.closed.origin.x, door.closed.origin.y, door.closed.origin.z, turned.get_angle()))
	_image.set_pixel(index, 1, Color(axis.x, axis.y, axis.z, 0.0))
	_image.set_pixel(index, 3, Color(off.x, off.y, off.z, 0.0))
	_changed = true


## The leaf goes to `angle` (rad); `now`: at once, as after a join.
func turn(index: int, angle: float, now := false) -> void:
	if index < 0 or index >= doors.size():
		return
	var door := doors[index]
	door.target = angle
	if door.gone:            # it hangs so when it is there again (`show_leaf`)
		door.angle = angle
		return
	if now:
		door.angle = angle
	moved[index] = now
	_moving[index] = door


## The player with the eye at `eye` uses the door: the new target angle.
func use(index: int, eye: Vector3) -> float:
	if gates.has(index):
		var leaves := gates[index].filter(func(l: Array) -> bool: return not doors[l[0]].gone)
		var opens := leaves.all(func(l: Array) -> bool: return doors[l[0]].target == 0.0)
		for l: Array in leaves:
			turn(l[0], l[1] if opens else 0.0)
			used.emit(l[0], doors[l[0]].target)
		return doors[index].target
	var angle := 0.0 if doors[index].target != 0.0 else _swing(doors[index], eye)
	turn(index, angle)
	used.emit(index, angle)
	return angle


## The angle to which the closed door opens.
func _swing(door: Door, eye: Vector3) -> float:
	if door.hatch:
		return door.open_angle
	# the leaf opens away from the player; a turn by +90° about y sends its direction (dx, dz) to (dz, −dx)
	var p := door.pose().affine_inverse() * eye
	var middle := door.box.get_center()
	var away := absf(door.open_angle) * (-1.0 if middle.z * p.x - middle.x * p.z > 0.0 else 1.0)
	var in_sweep := Vector2(p.x, p.z).length() < 2.0 * Vector2(middle.x, middle.z).length() + 0.4
	return door.open_angle if door.fixed and (signf(door.open_angle) == signf(away) or not in_sweep) else away


## The doors whose leaves turn now.
func turning() -> Array[Door]:
	return _moving.values()


func _physics_process(delta: float) -> void:
	if _changed:
		_changed = false
		_parts.update(_image)
	if _moving.is_empty():
		return
	for index: int in _moving.keys():
		var door := _moving[index]
		if door.angle != door.target:
			moved[index] = false
		door.angle = move_toward(door.angle, door.target, TURN * delta)
		door.body.transform = door.pose()
		_write(door)
		if door.angle == door.target:
			_moving.erase(index)
	_parts.update(_image)
