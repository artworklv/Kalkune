class_name Lit
extends RefCounted
## The materials of the models that other modules load (weapons, vehicles, people): `Lit.from(material)` keeps the textures, the
## colour, the metal, the relief, the alpha and the own light of a StandardMaterial3D, and gives it the lamps of the rooms, the
## fog, the sky and the right sun of this game (lit.gdshaderinc). One shader for each set of features.

static var _shaders: Dictionary[String, Shader] = {}


## `wet` = the row of the weather table that the rain uses for it, "" = it stays dry.
static func from(material: BaseMaterial3D, wet := "") -> ShaderMaterial:
	var modes := "specular_occlusion_disabled"
	if material.cull_mode == BaseMaterial3D.CULL_DISABLED:
		modes += ", cull_disabled"
	elif material.cull_mode == BaseMaterial3D.CULL_FRONT:
		modes += ", cull_front"
	if material.no_depth_test:
		modes += ", depth_test_disabled"
	var masked := material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
	var blend := material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not masked
	var filter: String = {BaseMaterial3D.TEXTURE_FILTER_NEAREST: "filter_nearest", BaseMaterial3D.TEXTURE_FILTER_LINEAR: "filter_linear",
		BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS: "filter_nearest_mipmap", BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS_ANISOTROPIC: "filter_nearest_mipmap_anisotropic",
		BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC: "filter_linear_mipmap_anisotropic"}.get(material.texture_filter, "filter_linear_mipmap")
	var normal: Texture2D = material.normal_texture if material.normal_enabled else null
	var head := "shader_type spatial;\nrender_mode %s;\n#define SAMPLING %s, %s\n" % [modes, filter, "repeat_enable" if material.texture_repeat else "repeat_disable"]
	for flag: Array in [["BLEND", blend], ["MASK", masked]]:
		if flag[1]:
			head += "#define %s\n" % flag[0]
	if not _shaders.has(head):
		var shader := Shader.new()
		shader.code = head + "#include \"res://environment/lit.gdshaderinc\"\n"
		_shaders[head] = shader
	var out := ShaderMaterial.new()
	out.resource_name = material.resource_name
	out.shader = _shaders[head]
	out.render_priority = material.render_priority
	out.set_shader_parameter("albedo", material.albedo_color)
	out.set_shader_parameter("albedo_map", material.albedo_texture)
	out.set_shader_parameter("vertex_color", material.vertex_color_use_as_albedo)
	out.set_shader_parameter("rough", material.roughness)
	out.set_shader_parameter("metal", material.metallic)
	if material is ORMMaterial3D:
		out.set_shader_parameter("rough_map", material.orm_texture)
		out.set_shader_parameter("metal_map", material.orm_texture)
	else:
		out.set_shader_parameter("rough_map", material.roughness_texture)
		out.set_shader_parameter("rough_part", _channel(material.roughness_texture_channel))
		out.set_shader_parameter("metal_map", material.metallic_texture)
		out.set_shader_parameter("metal_part", _channel(material.metallic_texture_channel))
	if normal:
		out.set_shader_parameter("has_normal", true)
		out.set_shader_parameter("normal_map", normal)
		out.set_shader_parameter("normal_scale", material.normal_scale)
	out.set_shader_parameter("cutoff", material.alpha_scissor_threshold)
	out.set_shader_parameter("uv_scale", Vector2(material.uv1_scale.x, material.uv1_scale.y))
	out.set_shader_parameter("uv_move", Vector2(material.uv1_offset.x, material.uv1_offset.y))
	if material.emission_enabled:
		var c := material.emission.srgb_to_linear() * material.emission_energy_multiplier
		out.set_shader_parameter("glow", Vector3(c.r, c.g, c.b))
		out.set_shader_parameter("glow_map", material.emission_texture)
	if wet != "":
		EnvironmentWeather.dress(out, wet)
	return out


## A shape of the engine in the form of the models, with white colours: another form is a render pipeline more.
static func painted(shape: PrimitiveMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whiten(shape.get_mesh_arrays()))
	out.surface_set_material(0, shape.material)
	return out


## White colours for a mesh that has none.
static func whiten(arrays: Array) -> Array:
	if arrays[Mesh.ARRAY_COLOR] == null:
		var white := PackedColorArray()
		white.resize(arrays[Mesh.ARRAY_VERTEX].size())
		white.fill(Color.WHITE)
		arrays[Mesh.ARRAY_COLOR] = white
	return arrays


## Gives all surfaces of the meshes below `root` such materials; the same source gives the same material.
static func dress(root: Node, made: Dictionary = {}) -> void:
	for node: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		for i in node.mesh.get_surface_count():
			var old := node.get_active_material(i)
			if old is BaseMaterial3D:
				if not made.has(old):
					made[old] = from(old)
				node.set_surface_override_material(i, made[old])


static func _channel(c: BaseMaterial3D.TextureChannel) -> Vector4:
	match c:
		BaseMaterial3D.TEXTURE_CHANNEL_RED: return Vector4(1, 0, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return Vector4(0, 1, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return Vector4(0, 0, 1, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return Vector4(0, 0, 0, 1)
	return Vector4(1, 1, 1, 0) / 3.0
