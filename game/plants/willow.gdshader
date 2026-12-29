shader_type spatial;
render_mode specular_occlusion_disabled, cull_back;
// The leaves of the willows at the pond (pond.js of the old game): each card has a face for each side and the normals of a round
// crown. Its lower end sways; the shadow maps keep the cards at rest.
#define LIGHT_WRAP 0.2
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#include "res://world/texels.gdshaderinc"
#include "res://plants/veil.gdshaderinc"
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float cutoff = 0.5;
uniform float rough = 0.9;
varying vec3 at;

void vertex() {
	float hang = UV.y * UV.y, ph = dot(VERTEX.xz, vec2(0.37, 0.61)), wind = 0.35 + 0.65 * env_state.y;
	float s = sin(env_state.x * 1.3 + ph) * 0.6 + sin(env_state.x * 2.9 + ph * 1.7) * 0.25;
	if (!IN_SHADOW_PASS) {
		VERTEX.xz += vec2(0.8, 0.6) * (s * wind * 0.28 * hang);
		VERTEX.y += abs(s) * wind * 0.04 * hang;
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 texel = SMOOTH_TEXELS(albedo_map, UV);
	vec2 texels = fwidth(UV * vec2(textureSize(albedo_map, 0)));
	// more alpha for each mip level: a far crown keeps its leaves
	ALPHA = texel.a * (1.0 + max(0.0, log2(max(max(texels.x, texels.y), 1e-6))) * 0.22);
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	if (!IN_SHADOW_PASS && dither(FRAGCOORD.xy) < veil(VERTEX)) discard;
	vec3 color = env_linear(texel.rgb) * env_linear(albedo.rgb), bump = vec3(0.0);
	float roughness = rough, metal = 0.0, sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 n = to_game * NORMAL;
	env_surface(at, n, vec4(1.0), false, color, roughness, metal, bump);
	vec3 lamp = lamp_surface(at, n, n, to_game * VIEW, color, roughness, metal, sky);
	ENV_OUTPUT(at, color, roughness, metal, sky, lamp)
}

#include "res://world/light.gdshaderinc"
