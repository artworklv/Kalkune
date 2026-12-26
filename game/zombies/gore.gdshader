shader_type spatial;
render_mode cull_disabled;
// A torn part that flies or lies.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"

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
	vec4 texel = texture(albedo_map, UV);
	if (texel.a < 0.5) discard;
	vec4 orm = texture(orm_map, UV);
	vec3 color = texel.rgb;
	float roughness = orm.g;
	weather(game_at, game_normal, color, roughness);
	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = orm.b;
	EMISSION = lamplight(game_at, game_normal, color);
	NORMAL_MAP = texture(normal_map, UV).rgb;
}
