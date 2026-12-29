shader_type spatial;
render_mode cull_disabled, specular_occlusion_disabled;
// A torn part that flies or lies.
#include "res://zombies/light.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec4 texel = SMOOTH_TEXELS(albedo_map, UV);
	if (texel.a < 0.5) discard;
	vec4 orm = SMOOTH_TEXELS(orm_map, UV);
	vec3 color = PAINT(texel.rgb), shine = vec3(0.0);
	float roughness = orm.g, metallic = orm.b;
#define GRAIN SMOOTH_TEXELS(normal_map, UV).rgb
#include "res://zombies/lit.gdshaderinc"
}
