extends RefCounted
## The materials of the waters (water.gdshaderinc): "pond", "river", "lake", "flow". One of each for the whole game. Static, as the
## module `territory` starts before `plants`.

static var _made: Dictionary[String, ShaderMaterial] = {}


static func material(kind: String) -> ShaderMaterial:
	if not _made.has(kind):
		var shader := Shader.new()
		# the bottom is drawn before (opaque); rain and smoke under the surface are hidden by its depth
		shader.code = "shader_type spatial;\nrender_mode depth_draw_always, cull_disabled, specular_occlusion_disabled;\n#define WATER_%s\n#include \"res://plants/water.gdshaderinc\"\n" % kind.to_upper()
		var out := ShaderMaterial.new()
		out.resource_name = "k16_%s_water" % kind
		out.shader = shader
		out.set_shader_parameter("wx_part", 1.0)
		_made[kind] = out
	return _made[kind]
