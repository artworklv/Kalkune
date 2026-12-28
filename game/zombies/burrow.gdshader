shader_type spatial;
render_mode cull_disabled, specular_occlusion_disabled;
// A hole of the dead: the soil that swells, the dark hole with its rim, the loose soil after it. The mesh lies on the ground; the depth
// of the hole is only in the picture: the ray of the eye goes on to a wall or to the bottom under the disc.
#include "res://zombies/light.gdshaderinc"

const float DEEP = 0.75;         // m
const float LIFT = 0.03;         // m over the ground

varying vec3 game_at;
varying vec3 game_normal;
varying vec3 local_at;           // x and z: 1 = the edge of the hole; y in m
varying vec3 local_eye;
varying flat vec4 state;         // swell, open, seed, the kind of the ground (+ 0.5 = it broke once)

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

// the height over the ground at `p`
float height(vec2 p, vec4 s) {
	float u = length(p), n = noise(p * 3.1 + s.z * 40.0) - 0.5, broke = step(0.25, fract(s.w));
	float mound = 0.19 * s.x * max(0.0, 1.0 - u * u / 1.7) * (1.0 + n);
	float heap = 0.10 * s.x * max(0.0, 1.0 - u * u / 2.6) * (1.0 + 1.6 * n);
	float rim = (0.15 + 0.12 * n) * exp(-pow((u - 1.2) / 0.24, 2.0));
	return LIFT + mix(mix(mound, heap, broke), rim, s.y) - 0.35 * smoothstep(1.55, 1.9, u);
}

void vertex() {
	state = INSTANCE_CUSTOM;
	vec2 p = VERTEX.xz;
	float h = height(p, state), dx = height(p + vec2(0.05, 0.0), state) - h, dz = height(p + vec2(0.0, 0.05), state) - h;
	VERTEX.y = h;
	NORMAL = normalize(vec3(-dx / 0.05, 0.7, -dz / 0.05));
	local_at = VERTEX;
	local_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec2 p = local_at.xz;
	float u = length(p), a = atan(p.y, p.x), grit = noise(p * 26.0 + state.z * 9.0), clod = noise(p * 7.0 + state.z * 31.0);
	// loose soil has a torn edge; before the break it shows only where it comes through the grass
	float edge = 1.18 + 0.5 * clod + 0.12 * grit;
	if (u > edge * mix(0.45 + 0.55 * state.x, 1.0, state.y)) discard;
	int kind = int(state.w);
	vec3 soil = kind == 6 ? vec3(0.26, 0.19, 0.105) : kind == 5 ? vec3(0.15, 0.135, 0.115) : kind == 0 ? vec3(0.052, 0.034, 0.021) : vec3(0.075, 0.068, 0.06);
	vec3 color = soil * (0.55 + 0.6 * grit + 0.35 * clod), shine = vec3(0.0);
	float roughness = 0.95, metallic = 0.0;
	float mouth = 0.98 * smoothstep(0.0, 1.0, state.y) + 0.09 * (noise(vec2(a * 2.2 + 7.0, state.z * 50.0)) - 0.5);
	if (state.y > 0.02 && u < mouth) {
		vec3 way = local_at - local_eye;
		// p + way * s meets the wall
		float A = max(dot(way.xz, way.xz), 1e-6), B = dot(p, way.xz), C = u * u - mouth * mouth;
		float s = (-B + sqrt(max(B * B - A * C, 0.0))) / A, down = min(way.y, -1e-4), under = -down * s;
		vec2 at = p + way.xz * s;
		if (under > DEEP) at = p + way.xz * (DEEP / -down);
		float deep = min(under, DEEP), ring = noise(vec2(atan(at.y, at.x) * 5.0, deep * 14.0) + state.z * 20.0);
		vec3 wall = mix(soil, vec3(0.13, 0.07, 0.03), smoothstep(0.1, 0.35, deep) * step(float(kind), 4.5)) * (0.5 + 0.8 * ring);
		color = wall * exp(-5.5 * deep);
	} else if (state.y > 0.02) {
		color *= mix(0.6, 1.0, smoothstep(mouth, mouth + 0.12, u));
	}
#include "res://zombies/lit.gdshaderinc"
}
