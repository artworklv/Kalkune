class_name Site
extends Node3D
## The site: 8 houses, the garages, the yard, the quarter. web/src/site.js joined their meshes; here they get their
## materials, their collision and their doors. A door has the number that the server uses.

## The player used a door: its new target angle, for the server.
signal used(index: int, angle: float)

const TURN := 2.6            ## rad/s: a leaf
const ROWS := 3              ## of `parts` (site.gdshaderinc)
const LAYER_WORLD := 1
const LAYER_DOORS := 2
const LAYER_PANES := 4

class Door:
	var index: int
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
	var body: StaticBody3D

	func pose() -> Transform3D:
		return Transform3D(Basis(axis, angle) * closed.basis, closed.origin)

## The textures that the materials of the territory have too (`k16_share`): name -> [image, normal image]. `territory` empties it.
const SHARED: Array[String] = ["k16_asphalt", "k16_ceiling", "k16_curb", "k16_dirt", "k16_door_planks", "k16_grass", "k16_linoleum", "k16_porch", "k16_wallpaper", "k16_wt_mesh"]

var doors: Array[Door] = []
var shared_images: Dictionary[String, Array] = {}
## The height of the ground on a net: x0, z0, cell, nx, nz (m), h.
var ground: Dictionary
var ground_heights: PackedFloat32Array
var classes: Array
var _image: Image
var _parts: ImageTexture
var _moving: Dictionary[int, Door] = {}
var _shaders: Dictionary[String, Shader] = {}
var _code := FileAccess.get_file_as_string("res://world/site.gdshaderinc")


## `pack`: the answer of buildSite. Waits a frame now and then: the page must answer.
func build(pack: Pack) -> void:
	classes = pack.doc.classes
	await _build_doors(pack.doc.doors)
	ground = pack.doc.ground
	ground_heights = pack.floats(ground.h)
	var textures: Array[ImageTexture] = []
	var keep: Dictionary[int, Image] = {}
	for m: Dictionary in pack.doc.materials:
		if m.name in SHARED:
			for t: Variant in [m.map, m.normal]:
				if t != null:
					keep[int(t.image)] = null
	for entry: Dictionary in pack.doc.images:
		var image := pack.image(entry)
		if keep.has(textures.size()):
			keep[textures.size()] = image
		textures.append(ImageTexture.create_from_image(image))
		if textures.size() % 24 == 0:
			await get_tree().process_frame
	for m: Dictionary in pack.doc.materials:
		if m.name in SHARED:
			shared_images[m.name] = [keep.get(int(m.map.image)) if m.map != null else null, keep.get(int(m.normal.image)) if m.normal != null else null]
	var materials: Dictionary[String, ShaderMaterial] = {}
	var shared: Dictionary[String, Dictionary] = {}
	for m: Dictionary in pack.doc.materials:
		shared[m.name] = m
	for i in pack.doc.batches.size():
		var b: Dictionary = pack.doc.batches[i]
		var m: Dictionary = pack.doc.materials[int(b.material)]
		var key := "%s|%s|%s" % [m.name, b.kind == "part", b.has("col")]
		if not materials.has(key):
			materials[key] = _material(m, shared, textures, b.kind == "part", b.has("col"))
		var node := MeshInstance3D.new()
		node.name = "%s_%s_%d" % [b.section, b.kind, i]
		node.mesh = _mesh(pack, b)
		node.material_override = materials[key]
		if m.alpha == "BLEND" or b.kind == "prop":
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		if i % 128 == 127:
			await get_tree().process_frame
	for c: Dictionary in pack.doc.collision + pack.doc.roads:
		_solid(pack, c)


func _mesh(pack: Pack, b: Dictionary) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pack.vec3(b.pos)
	a[Mesh.ARRAY_NORMAL] = pack.vec3(b.nor)
	a[Mesh.ARRAY_TEX_UV] = pack.vec2(b.uv)
	a[Mesh.ARRAY_INDEX] = pack.ints(b.idx)
	if b.has("col"):
		a[Mesh.ARRAY_COLOR] = pack.colors(b.col)
	var flags := 0
	if b.has("part"):
		a[Mesh.ARRAY_CUSTOM0] = pack.floats(b.part)
		flags = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)
	if b.kind == "part":
		mesh.custom_aabb = mesh.get_aabb().grow(1.6)      # an open leaf
	return mesh


func _material(m: Dictionary, shared: Dictionary[String, Dictionary], textures: Array[ImageTexture], part: bool, colored: bool) -> ShaderMaterial:
	# `k16_share`: the textures of another material in the colour `k16_tint`
	var source: Dictionary = shared.get(m.get("k16_share", ""), m)
	var head := "shader_type spatial;\n"
	if m.both:
		head += "render_mode cull_disabled;\n"
	var nearest: bool = source.map != null and source.map.nearest
	head += "#define SAMPLING %s\n" % ("filter_nearest_mipmap_anisotropic, repeat_enable" if nearest else "filter_linear_mipmap_anisotropic, repeat_enable")
	for flag: Array in [["PART", part], ["VERTEX_COLOR", colored], ["HAS_NORMAL", source.normal != null], ["BLEND", m.alpha == "BLEND"], ["MASK", m.alpha == "MASK"]]:
		if flag[1]:
			head += "#define %s\n" % flag[0]
	if not _shaders.has(head):
		var shader := Shader.new()
		shader.code = head + _code
		_shaders[head] = shader
	var out := ShaderMaterial.new()
	out.resource_name = m.name
	out.shader = _shaders[head]
	var color: Array = m.color
	if m.has("k16_tint"):
		color = [m.k16_tint[0], m.k16_tint[1], m.k16_tint[2], color[3]]
	out.set_shader_parameter("albedo", Color(color[0], color[1], color[2], color[3]).linear_to_srgb())
	out.set_shader_parameter("rough", m.rough)
	out.set_shader_parameter("metal", m.metal)
	out.set_shader_parameter("cutoff", m.cutoff)
	if source.map != null:
		out.set_shader_parameter("albedo_map", textures[int(source.map.image)])
	if source.orm != null:
		out.set_shader_parameter("orm_map", textures[int(source.orm.image)])
	if source.normal != null:
		out.set_shader_parameter("normal_map", textures[int(source.normal.image)])
		out.set_shader_parameter("normal_scale", source.normal.scale)
	if part:
		out.set_shader_parameter("parts", _parts)
	return out


## The faces of one section with one surface class. The class is the meta `surface` of the body.
func _solid(pack: Pack, c: Dictionary) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(pack.vec3(c.faces))
	var node := CollisionShape3D.new()
	node.shape = shape
	var body := StaticBody3D.new()
	body.name = "solid_%s_%s_%d" % [c.house, c.section, c.surface]
	body.collision_layer = LAYER_WORLD
	body.collision_mask = 0
	body.set_meta("surface", classes[int(c.surface)])
	body.set_meta("house", int(c.house))
	if c.has("ground") and int(c.ground) >= 0:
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
		door.house = int(d.house)
		door.kind = d.kind
		door.hatch = d.kind == "hatch" or d.kind == "lift"
		door.fixed = d.fixed
		door.open_angle = d.open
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
	_image.set_pixel(door.index, 1, Color(door.axis.x, door.axis.y, door.axis.z, 1.0 if door.gone else 0.0))


## The leaf goes to `angle` (rad); `now`: at once, as after a join.
func turn(index: int, angle: float, now := false) -> void:
	if index < 0 or index >= doors.size():
		return
	var door := doors[index]
	door.target = angle
	if now:
		door.angle = angle
	_moving[index] = door


## The player with the eye at `eye` uses the door: the new target angle.
func use(index: int, eye: Vector3) -> float:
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


func _physics_process(delta: float) -> void:
	if _moving.is_empty():
		return
	for index: int in _moving.keys():
		var door := _moving[index]
		door.angle = move_toward(door.angle, door.target, TURN * delta)
		door.body.transform = door.pose()
		_write(door)
		if door.angle == door.target:
			_moving.erase(index)
	_parts.update(_image)
