class_name Glb
extends RefCounted
## A GLB that web/src/flattenGlb.js wrote: nodes, meshes and textures without GLTFDocument (it copies the whole
## file for each accessor). Static models only; a model with a skeleton goes through GLTFDocument.

const LINEAR_MIPMAP := 9987

var doc: Dictionary
var nodes: Array
var _data: PackedByteArray
var _bin: int
var _meshes: Dictionary[int, ArrayMesh] = {}
var _materials: Dictionary[int, StandardMaterial3D] = {}
var _textures: Dictionary[int, ImageTexture] = {}


static func open(data: PackedByteArray) -> Glb:
	if data.size() < 28 or data.decode_u32(0) != 0x46546C67:
		return null
	var glb := Glb.new()
	var json_size := data.decode_u32(12)
	glb._data = data
	glb._bin = 28 + json_size
	glb.doc = JSON.parse_string(data.slice(20, 20 + json_size).get_string_from_utf8())
	glb.nodes = glb.doc.nodes
	return glb


func roots() -> Array:
	return doc.scenes[int(doc.get("scene", 0))].nodes


func transform(node: Dictionary) -> Transform3D:
	if node.has("matrix"):
		var m: Array = node.matrix
		return Transform3D(Vector3(m[0], m[1], m[2]), Vector3(m[4], m[5], m[6]), Vector3(m[8], m[9], m[10]), Vector3(m[12], m[13], m[14]))
	var q: Array = node.get("rotation", [0, 0, 0, 1])
	var s: Array = node.get("scale", [1, 1, 1])
	var t: Array = node.get("translation", [0, 0, 0])
	return Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3])) * Basis.from_scale(Vector3(s[0], s[1], s[2])), Vector3(t[0], t[1], t[2]))


func positions(primitive: Dictionary) -> PackedVector3Array:
	return _run(primitive.attributes.POSITION, 12).to_vector3_array()


func indices(primitive: Dictionary) -> PackedInt32Array:
	return _run(primitive.indices, 4).to_int32_array()


func scalars(primitive: Dictionary, attribute: String) -> PackedFloat32Array:
	return _run(primitive.attributes[attribute], 4).to_float32_array()


## The arrays of a primitive for ArrayMesh. Feature numbers of the territory go to CUSTOM0 (x = house, y = part).
func arrays(primitive: Dictionary) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var at: Dictionary = primitive.attributes
	a[Mesh.ARRAY_VERTEX] = positions(primitive)
	a[Mesh.ARRAY_INDEX] = indices(primitive)
	if at.has("NORMAL"):
		a[Mesh.ARRAY_NORMAL] = _run(at.NORMAL, 12).to_vector3_array()
	if at.has("TEXCOORD_0"):
		a[Mesh.ARRAY_TEX_UV] = _run(at.TEXCOORD_0, 8).to_vector2_array()
	if at.has("TEXCOORD_1"):
		a[Mesh.ARRAY_TEX_UV2] = _run(at.TEXCOORD_1, 8).to_vector2_array()
	if at.has("COLOR_0"):
		a[Mesh.ARRAY_COLOR] = _run(at.COLOR_0, 16).to_color_array()
	return a


func mesh(index: int) -> ArrayMesh:
	if _meshes.has(index):
		return _meshes[index]
	var m := ArrayMesh.new()
	for p: Dictionary in doc.meshes[index].primitives:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays(p))
		if p.has("material"):
			m.surface_set_material(m.get_surface_count() - 1, material(int(p.material)))
	_meshes[index] = m
	return m


func material(index: int) -> StandardMaterial3D:
	if _materials.has(index):
		return _materials[index]
	var d: Dictionary = doc.materials[index]
	var pbr: Dictionary = d.get("pbrMetallicRoughness", {})
	var m := StandardMaterial3D.new()
	m.resource_name = d.get("name", "")
	var c: Array = pbr.get("baseColorFactor", [1, 1, 1, 1])
	m.albedo_color = Color(c[0], c[1], c[2], c[3]).linear_to_srgb()
	m.roughness = pbr.get("roughnessFactor", 1.0)
	m.metallic = pbr.get("metallicFactor", 1.0)
	if pbr.has("baseColorTexture"):
		m.albedo_texture = texture(int(pbr.baseColorTexture.index))
		m.texture_filter = _filter(int(pbr.baseColorTexture.index))
	if pbr.has("metallicRoughnessTexture"):
		var t := texture(int(pbr.metallicRoughnessTexture.index))
		m.roughness_texture = t
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic_texture = t
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	if d.has("normalTexture"):
		m.normal_enabled = true
		m.normal_texture = texture(int(d.normalTexture.index))
		m.normal_scale = d.normalTexture.get("scale", 1.0)
	if d.has("emissiveFactor") or d.has("emissiveTexture"):
		var e: Array = d.get("emissiveFactor", [0, 0, 0])
		m.emission_enabled = true
		m.emission = Color(e[0], e[1], e[2]).linear_to_srgb()
		m.emission_energy_multiplier = d.get("extensions", {}).get("KHR_materials_emissive_strength", {}).get("emissiveStrength", 1.0)
		if d.has("emissiveTexture"):
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			m.emission_texture = texture(int(d.emissiveTexture.index))
	match d.get("alphaMode", "OPAQUE"):
		"BLEND":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		"MASK":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = d.get("alphaCutoff", 0.5)
	if d.get("doubleSided", false):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k: String in d.get("extras", {}):
		m.set_meta(k, d.extras[k])
	_materials[index] = m
	return m


## Unpacks all textures, one in a step: a large one takes 0.3 s.
func unpack(tree: SceneTree) -> void:
	for i in doc.get("textures", []).size():
		await Pace.rest(tree)
		texture(i)
	await Pace.rest(tree)


func texture(index: int) -> ImageTexture:
	var t: Dictionary = doc.textures[index]
	var source := int(t.get("extensions", {}).get("KHR_texture_basisu", t).source)
	if _textures.has(source):
		return _textures[source]
	var d: Dictionary = doc.images[source]
	var bytes := _data.slice(_bin + int(d.run[0]), _bin + int(d.run[0]) + int(d.run[1]))
	var image := Image.new()
	if d.get("raw"):
		image = Pack.ready_image(d.raw, bytes)
	else:
		var err := Pack.load_ktx(image, bytes) if d.mimeType == "image/ktx2" else image.load_png_from_buffer(bytes)
		if err != OK:
			push_error("glb: texture %d: %s" % [index, error_string(err)])
	_textures[source] = ImageTexture.create_from_image(image)
	return _textures[source]


## Another picture in the place of picture `source`: all materials that have it show the new one.
func set_picture(source: int, image: Image) -> void:
	if _textures.has(source):
		_textures[source].set_image(image)


func _filter(index: int) -> BaseMaterial3D.TextureFilter:
	var s: Dictionary = doc.samplers[int(doc.textures[index].get("sampler", 0))] if doc.has("samplers") else {}
	if int(s.get("minFilter", LINEAR_MIPMAP)) == LINEAR_MIPMAP:
		return BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC


func _run(accessor: int, stride: int) -> PackedByteArray:
	var r: Array = doc.runs[str(accessor)]
	var at := _bin + int(r[0])
	return _data.slice(at, at + int(r[1]) * stride)
