shader_type spatial;
render_mode cull_disabled;
// A zombie of the MultiMesh of its look: INSTANCE_CUSTOM.x = its row of `state`.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#include "res://zombies/skin.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D glow_map : source_color, filter_linear_mipmap, repeat_enable;
uniform float glow = 0.0;
uniform float cutoff = 0.5;

varying vec3 game_at;
varying vec3 game_normal;
varying vec3 rest_at;
varying flat int body_row;

void vertex() {
	Body body = body_of(int(INSTANCE_CUSTOM.x + 0.5));
	ivec4 bone = ivec4(CUSTOM0 * 255.0 + 0.5);
	vec4 weight = CUSTOM1 / max(dot(CUSTOM1, vec4(1.0)), 0.001);
	mat4 m = bone_of(body, bone.x) * weight.x;
	if (weight.y > 0.0) m += bone_of(body, bone.y) * weight.y;
	if (weight.z > 0.0) m += bone_of(body, bone.z) * weight.z;
	if (weight.w > 0.0) m += bone_of(body, bone.w) * weight.w;
	rest_at = VERTEX;
	body_row = body.row;
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(m) * NORMAL);
	TANGENT = normalize(mat3(m) * TANGENT);
	BINORMAL = normalize(mat3(m) * BINORMAL);
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec4 texel = texture(albedo_map, UV);
	if (texel.a < cutoff) discard;
	vec4 orm = texture(orm_map, UV);
	float roughness = orm.g, metallic = orm.b, wet = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 wound = texelFetch(state, ivec2(4 + i, body_row), 0);
		if (wound.w <= 0.0) break;
		vec3 d = rest_at - wound.xyz;
		float r = length(d) / wound.w;
		r += 0.28 * sin(d.x * 190.0 + float(i)) * sin(d.y * 170.0) + 0.2 * sin(d.z * 230.0 + d.y * 90.0);
		// the blood runs down
		r = min(r, max(abs(d.x) * 5.0 / wound.w, max(d.y, -d.y / 4.0) / wound.w));
		float s = 1.0 - smoothstep(0.55, 1.0, r);
		texel.rgb = mix(texel.rgb, r < 0.3 ? vec3(0.012, 0.001, 0.001) : vec3(0.09, 0.006, 0.004), s);
		wet = max(wet, s);
	}
	roughness = mix(roughness, 0.22, wet);
	weather(game_at, game_normal, texel.rgb, roughness);
	ALBEDO = texel.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = lamplight(game_at, game_normal, texel.rgb) + texture(glow_map, UV).rgb * glow;
	NORMAL_MAP = texture(normal_map, UV).rgb;
}
