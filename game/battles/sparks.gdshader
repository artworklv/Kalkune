shader_type spatial;
render_mode unshaded, skip_vertex_transform, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The light of a battle far away: tracers, flashes and the glow. All of them are one MultiMesh. An instance has its two ends, its
// width and its least width on the screen. What is farther than the camera sees is drawn nearer and smaller, in the same direction.
#include "res://fx/colors.gdshaderinc"

const float SHELL = 1100.0;        // m: battles.gd has the same
const float LEAST_LONG = 6.0;      // px of a tracer
const float WEAKEST = 0.25;        // a line that is wider than in truth is weaker, but not below this

varying flat vec3 light;
varying flat float kind;           // 0 a tracer, 1 a flash, 2 the glow
varying vec2 at;

void vertex() {
	vec3 a = MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD, b = MODEL_MATRIX[0].xyz - CAMERA_POSITION_WORLD, size = MODEL_MATRIX[1].xyz;
	float ka = min(1.0, SHELL / length(a)), kb = min(1.0, SHELL / length(b));
	a = mat3(VIEW_MATRIX) * a * ka;
	b = mat3(VIEW_MATRIX) * b * kb;
	light = MODEL_MATRIX[2].xyz;
	kind = size.z;
	at = VERTEX.xy * 2.0;
	if (max(a.z, b.z) > -1.0) {
		VERTEX = vec3(0.0);
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
	} else {
		// on a plane 1 m before the eye
		float px = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y), real = size.x * ka / -a.z, wide = max(real, size.y * px);
		vec2 from = a.xy / -a.z, to = b.xy / -b.z, way = to - from;
		float len = length(way), room = kind == 0.0 ? max(len, LEAST_LONG * px) : wide;
		vec2 along = len > 1e-6 ? way / len : vec2(1.0, 0.0);
		if (kind == 0.0) light *= max(WEAKEST, min(1.0, real / wide));
		if (kind == 2.0) room *= 1.5;       // the light lies on the land
		vec2 p = 0.5 * (from + to) + along * VERTEX.y * room + vec2(-along.y, along.x) * VERTEX.x * wide;
		float z = mix(a.z, b.z, VERTEX.y + 0.5);
		VERTEX = vec3(p * -z, z);
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float r = length(at), k;
	if (kind == 0.0) k = 1.0 - smoothstep(0.35, 1.0, abs(at.x));
	else if (kind == 1.0) k = exp(-3.5 * r * r) * (1.0 - smoothstep(0.7, 1.0, r));
	else {
		// soft in the numbers of the picture and not in the light: else the root of the sRGB code gives it an edge; the noise hides the steps of 8 bits
		float soft = max(0.0, 1.0 - r * r), noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		ALBEDO = max(vec3(0.0), to_srgb_step(light) * soft * soft * soft * soft + (noise - 0.5) / 255.0 * step(0.001, soft));
		k = -1.0;
	}
	if (k >= 0.0) ALBEDO = to_srgb_step(light * k);
	ALPHA = 1.0;
}
