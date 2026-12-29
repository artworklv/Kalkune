shader_type spatial;
render_mode cull_disabled, specular_occlusion_disabled;
// A zombie of the MultiMesh of its look: INSTANCE_CUSTOM.x = its row of `state`, y = the earth on it 0..1, z = the eyes shine so much more.
#include "res://zombies/light.gdshaderinc"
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
varying flat vec2 body_soil;     // the earth on it, how much more the eyes shine

void vertex() {
	Body body = body_of(int(INSTANCE_CUSTOM.x + 0.5));
	ivec4 bone = ivec4(CUSTOM0 + 0.5);
	vec4 weight = CUSTOM1 / max(dot(CUSTOM1, vec4(1.0)), 0.001);
	mat4 m = mat4(0.0);
	for (int i = 0; i < 4; i++) {      // a loop: 4 calls are 4 copies for the driver, 0.6 s of work
		if (weight[i] > 0.0) m += bone_of(body, bone[i]) * weight[i];
	}
	rest_at = VERTEX;
	body_row = body.row;
	body_soil = INSTANCE_CUSTOM.yz;
	VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mat3(m) * NORMAL);
	TANGENT = normalize(mat3(m) * TANGENT);
	BINORMAL = normalize(mat3(m) * BINORMAL);
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec4 texel = SMOOTH_TEXELS(albedo_map, UV);
	if (texel.a < cutoff) discard;
	vec4 orm = SMOOTH_TEXELS(orm_map, UV);
	vec3 color = PAINT(texel.rgb);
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
		color = mix(color, r < 0.3 ? vec3(0.012, 0.001, 0.001) : vec3(0.09, 0.006, 0.004), s);
		wet = max(wet, s);
	}
	roughness = mix(roughness, 0.22, wet);
	if (body_soil.x > 0.0) {
		// earth lies on what looks up, and in patches on the rest
		float grain = texture(orm_map, UV * 5.0).g, patch_ = 0.5 + 0.25 * sin(rest_at.x * 31.0 + rest_at.y * 17.0) + 0.25 * sin(rest_at.z * 37.0 - rest_at.y * 23.0);
		float lies = smoothstep(0.55, 0.75, body_soil.x * (0.55 + 0.35 * normalize(game_normal).y) + 0.4 * patch_ * body_soil.x + 0.25 * (grain - 0.5));
		color = mix(color, vec3(0.060, 0.040, 0.025) * (0.6 + 0.8 * grain), lies * 0.9);
		roughness = mix(roughness, 0.95, lies);
		metallic *= 1.0 - lies;
	}
	vec3 shine = PAINT(texture(glow_map, UV).rgb) * glow * (1.0 + body_soil.y);
#define GRAIN SMOOTH_TEXELS(normal_map, UV).rgb
#include "res://zombies/lit.gdshaderinc"
}
