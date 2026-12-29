shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
// The reeds at the lake (reeds.js of the old game): a clump = crossed planes with a painted picture of many stalks. The instance:
// INSTANCE_CUSTOM = the picture, the tone. The picture has the straw over black (premultiplied), its colours are sRGB.
#define LEAF_SHADE 0.0
#include "res://plants/leaf.gdshaderinc"
const float FAR = 230.0, FADE = 50.0, PICTURES = 6.0;
uniform sampler2D atlas : filter_linear_mipmap_anisotropic, repeat_disable;
varying flat float seed;
varying vec3 tone;

void vertex() {
	float t = VERTEX.y, hgt = length(MODEL_MATRIX[1].xyz), wind = 0.45 + 0.75 * env_state.y;
	vec2 q = MODEL_MATRIX[3].xz;
	vec3 pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// the root stands, the top bends downwind with the gusts that travel over the bed, each clump with its flutter
	float gust = 0.55 + 0.45 * sin(dot(q, vec2(0.11, 0.07)) - env_state.x * 0.9);
	float s = sin(env_state.x * 1.7 + dot(q, vec2(1.3, 2.1))) * 0.6 + sin(env_state.x * 3.9 + dot(q, vec2(3.7, 1.9)) + VERTEX.x * 5.0) * 0.25;
	float bend = hgt * t * t * wind * (0.10 * gust + 0.045 * s);
	pos.xz += vec2(0.8, 0.6) * bend;
	pos.y -= 0.35 * bend * t + hgt * 1.05 * smoothstep(FAR - FADE, FAR, distance(q, CAMERA_POSITION_WORLD.xz));      // the end of the range: the clumps sink
	seed = floor(fract(dot(q, vec2(0.37, 0.73))) * 97.0);
	UV = vec2((INSTANCE_CUSTOM.x + clamp(UV.x, 0.004, 0.996)) / PICTURES, 1.0 - UV.y / 1.06);
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	tone = vec3(1.75, 1.55, 1.2) * COLOR.r * INSTANCE_CUSTOM.y;      // lighter than straw is: SSAO darkens thin stalks
	soft = env_ambient(n, 1.0) + lamps_on(pos);
	leaf_sun = vec3(max(dot(n, env_sun), 0.0));
	back = 0.0;
	vec4 v = VIEW_MATRIX * vec4(pos, 1.0);
	mist = env_fog_at(pos, CAMERA_POSITION_WORLD, -v.z);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(pos, 1.0)).xyz;
}

void fragment() {
	vec4 c = SMOOTH_TEXELS(atlas, UV);
	vec2 size = vec2(textureSize(atlas, 0)), texels = fwidth(UV * size);
	float lod = max(0.0, log2(max(max(texels.x, texels.y), 1e-6)));
	// where a stalk is thinner than a pixel the threshold is random for each cell of the picture: a far clump thins out
	vec2 cell = floor(UV * size / exp2(ceil(lod)));
	float h = fract(sin(dot(cell + seed, vec2(12.9898, 78.233))) * 43758.5453);
	if (c.a * (1.0 + 0.16 * lod) < mix(0.45, 0.12 + 0.8 * h, smoothstep(1.8, 3.4, lod)) || dither(FRAGCOORD.xy) < veil(VERTEX)) discard;
	LEAF_OUTPUT(env_linear(min(c.rgb / max(c.a, 0.02), vec3(1.0))) * tone, soft)
}
