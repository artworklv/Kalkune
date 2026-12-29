shader_type spatial;
render_mode cull_disabled, specular_occlusion_disabled;
// The ground over a burrow of the dead: cracks, a mound that swells in three pushes, a crust that breaks into plates, the hole with its
// loose rim, and the loose soil after it. The ground itself is cut by module `destruction` (terrain.js `burrow`), a little wider
// and deeper than this. 1 in the mesh = the rim: a circle at the height of the ground, on which the palms lie (climb.json).
// INSTANCE_CUSTOM: x = before the break −1..0 how long the cracks are, 0..1 how far it swelled; after it how far the hole is open.
//   y = s since the break. z = the seed 0..1, and how far it sank in hundredths of 1 as whole numbers.
//   w = the kind of the ground (module destruction), + 0.5 = it broke; 7 = a crow of assault/signs.gd: one material, no new program.
// `loose`: the pieces that a blast throws and that lie round a crater (destruction/debris.gd), as the materials of the site draw them. They
// lie where the holes are, and one shader for both is two render pipelines less (docs/modules.md, "Rules of the shaders").
#include "res://zombies/light.gdshaderinc"
#include "res://world/texels.gdshaderinc"

uniform bool loose = false;
uniform bool texels = false;         // they show near the eye
uniform bool relief_on = false;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float normal_scale = 1.0;
uniform bool packed_rough = false;       // the blue channel of the normal map is the roughness

const float LIFT = 0.02;         // m over the ground
const float CRUST = 1.1;         // s after the break when the plates go
const float PI2 = 6.2831853;

varying vec3 game_at;
varying vec3 game_normal;
varying vec3 place;              // x, z in the mesh; y in m
varying flat vec4 state;
varying vec2 piece;              // x: 0 = the soil, 1 = the top of a plate, 2 = its side; y = its seed

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

// the height of the mound, the thickness of a plate, the height of the rim (m), the way of the plates (1 = they tip and slide, 0 = none)
vec4 ground(int kind) {
	return kind == 0 ? vec4(0.18, 0.09, 0.12, 1.0) : kind == 1 || kind == 4 ? vec4(0.10, 0.06, 0.06, 0.8) : kind == 2 || kind == 3 ? vec4(0.08, 0.10, 0.07, 0.7)
		: kind == 5 ? vec4(0.12, 0.0, 0.10, 0.0) : vec4(0.15, 0.0, 0.08, 0.0);
}

// how wide the hole is, 1 = as the rim
float mouth(vec4 s) {
	return mix(0.36 * smoothstep(0.0, 0.12, s.y), 1.0, smoothstep(CRUST - 0.05, CRUST + 0.25, s.y)) * s.x;
}

// the soil at `p`: the height over the ground (m)
float height(vec2 p, vec4 s, float deep) {
	float u = length(p), seed = fract(s.z), n = noise(p * 2.6 + seed * 40.0) - 0.5, sank = floor(s.z) / 100.0, open = step(0.25, fract(s.w));
	vec4 g = ground(int(s.w));
	float dome = pow(max(0.0, 1.0 - u * u / 5.0), 2.0) * (1.0 + 1.1 * n);
	if (open < 0.5) {
		float x = clamp(s.x, 0.0, 1.0) * 3.0, push = int(s.w) == 1 || int(s.w) == 4 ? smoothstep(2.4, 2.8, x) : (floor(x) + smoothstep(0.0, 0.55, fract(x))) / 3.0;
		return g.x * dome * push - 0.05 * smoothstep(1.9, 2.4, u);
	}
	float m = mouth(s), crust = smoothstep(CRUST, CRUST + 0.5, s.y);
	float rim = mix(g.z, g.z * 0.67, smoothstep(2.5, 5.0, s.y)) * smoothstep(1.02, 1.5, u) * smoothstep(2.35, 1.55, u) * (1.0 + 1.3 * n);
	float heap = mix(mix(g.x * dome, 0.10 * dome * (1.0 + 1.5 * n), crust), rim, crust * s.x);
	heap *= 1.0 - sank;
	float edge = m * (1.0 + 0.05 * (noise(p / max(u, 0.01) * 3.0 + seed * 9.0) - 0.5) * smoothstep(0.0, 0.3, 1.0 - m));
	// before the crust goes the ground under it is whole: the hole of the hand is only as deep as the mound
	float down = mix(0.0, -deep, smoothstep(CRUST, CRUST + 0.12, s.y)), wall = u < edge ? down * (1.0 - pow(u / max(edge, 0.01), 5.0)) : 0.0;
	return mix(heap, 0.0, step(u, edge)) + wall - (0.06 + 0.1 * sank) * smoothstep(2.1, 2.4, u);
}

mat3 turn(vec3 axis, float angle) {
	float c = cos(angle), s = sin(angle), t = 1.0 - c;
	return mat3(vec3(t * axis.x * axis.x + c, t * axis.x * axis.y + s * axis.z, t * axis.x * axis.z - s * axis.y),
		vec3(t * axis.x * axis.y - s * axis.z, t * axis.y * axis.y + c, t * axis.y * axis.z + s * axis.x),
		vec3(t * axis.x * axis.z + s * axis.y, t * axis.y * axis.z - s * axis.x, t * axis.z * axis.z + c));
}

void vertex() {
	if (loose) {
		game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		game_normal = mat3(MODEL_MATRIX) * NORMAL;
	} else {
		state = INSTANCE_CUSTOM;
		float rim = length(MODEL_MATRIX[0].xyz), deep = rim > 0.8 ? 0.8 : 0.55, seed = fract(state.z);
		vec4 g = ground(int(state.w));
		vec2 p = VERTEX.xz;
		piece = vec2(UV2.y, UV2.x);
		if (state.w > 6.75) {
			VERTEX.y += UV2.y * 0.9 * sin(state.y * PI2) * state.x;
			piece = vec2(3.0, 0.0);
		} else if (UV2.x < 0.5) {
			float h = height(p, state, deep), dx = height(p + vec2(0.06, 0.0), state, deep) - h, dz = height(p + vec2(0.0, 0.06), state, deep) - h;
			VERTEX.y = LIFT + h;
			NORMAL = vec3(-dx / 0.06 / rim, 1.0, -dz / 0.06 / rim);
		} else {
			// a plate: it lies on the mound, then it tips over its outer edge and slides away; those in the middle fall into the hole
			vec2 middle = UV, away = normalize(middle + 0.001);
			float id = UV2.x, a = max(0.0, state.y - CRUST - 0.25 * hash(vec2(id, seed))), r = length(middle), rnd = hash(vec2(id, seed + 3.0));
			bool falls = r < 0.75;
			float go = fract(state.w) > 0.25 ? 1.0 - exp(-3.2 * a) : 0.0, size = g.w > 0.0 ? 1.0 : 0.0;
			vec3 local = vec3((p.x - middle.x) * rim, VERTEX.y * g.y, (p.y - middle.y) * rim);
			float tip = radians(mix(14.0, 52.0, rnd)) * go * g.w * (falls ? -1.0 : 1.0), slide = falls ? -0.3 * go : mix(0.2, 0.5, hash(vec2(seed, id))) / rim * go;
			vec3 axis = vec3(away.y, 0.0, -away.x);
			mat3 m = turn(axis, tip) * turn(vec3(0.0, 1.0, 0.0), (rnd - 0.5) * go);
			vec2 to = middle + away * slide;
			vec4 before = state;
			before.w = floor(state.w);
			before.x = fract(state.w) > 0.25 ? 1.0 : state.x;
			float top = height(middle, before, deep), rest = height(to, state, deep), fly = falls ? 0.0 : 0.22 * sin(PI * clamp(a * 2.2, 0.0, 1.0)) * rnd;
			float h = falls ? mix(top, -deep - 0.3, smoothstep(0.05, 0.5, a)) : mix(top, rest + abs(sin(tip)) * 0.1, go) + fly;
			if (fract(state.w) < 0.25 && state.x < 0.0) size = 0.0;
			vec3 stiff = vec3(to.x * rim, h - floor(state.z) / 100.0 * 0.4, to.y * rim) + m * local * size;
			// as long as it is whole the crust bends with the mound
			vec3 bent = vec3(p.x * rim, height(p, before, deep) + VERTEX.y * g.y * size, p.y * rim);
			VERTEX = (mix(bent, stiff, smoothstep(0.0, 0.12, go)) + vec3(0.0, LIFT + 0.012, 0.0)) / vec3(rim, 1.0, rim);
			NORMAL = m * NORMAL;
		}
		place = VERTEX;
		game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		NORMAL = normalize(NORMAL) / vec3(rim, 1.0, rim);      // the matrix makes it wide again
		game_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	}
}

vec3 cover(int kind, vec2 p, float grit, float clod) {
	if (kind == 0) {
		// torn turf: tufts of dead grass with earth between them
		float tuft = noise(p * 31.0) * 0.6 + noise(p * 67.0) * 0.4;
		return mix(vec3(0.066, 0.044, 0.027), mix(vec3(0.105, 0.088, 0.034), vec3(0.185, 0.142, 0.066), clod), smoothstep(0.38, 0.62, tuft + 0.25 * (clod - 0.4))) * (0.55 + 0.9 * grit);
	}
	if (kind == 1) return vec3(0.055, 0.055, 0.058) * (0.7 + 0.6 * grit);
	if (kind == 2) { vec2 q = abs(fract(p * 9.0) - 0.5); return max(q.x, q.y) > 0.43 ? vec3(0.05, 0.04, 0.03) : mix(vec3(0.12), vec3(0.2, 0.185, 0.17), hash(floor(p * 9.0))); }
	return vec3(0.2, 0.19, 0.175) * (0.75 + 0.5 * grit);
}

void fragment() {
	if (loose) {
		vec4 texel = texels ? NEAR_TEXELS(albedo_map, UV) : SMOOTH_TEXELS(albedo_map, UV), orm = texels ? NEAR_TEXELS(orm_map, UV) : SMOOTH_TEXELS(orm_map, UV);
		vec3 color = env_linear(texel.rgb) * env_linear(albedo.rgb), bump = vec3(0.0), grain = vec3(0.5);
		float roughness = orm.g * rough, metallic = orm.b * metal;
		if (relief_on) {
			grain = (texels ? NEAR_TEXELS(normal_map, UV) : SMOOTH_TEXELS(normal_map, UV)).rgb;
			if (packed_rough) roughness = clamp(roughness * 2.0 * grain.b, 0.03, 1.0);
		}
		vec3 side = normalize(game_normal);
		env_surface(game_at, side, vec4(1.0), false, color, roughness, metallic, bump);
		if (relief_on) NORMAL = env_relief(NORMAL, VERTEX, UV, grain.rg, normal_scale);
		if (bump != vec3(0.0)) NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * bump);
		float sky;
		mat3 to_game = mat3(INV_VIEW_MATRIX);
		vec3 lamp = lamp_surface(game_at, FRONT_FACING ? side : -side, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky);
		ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
	} else {
		vec2 p = place.xz;
		float seed = fract(state.z), u = length(p), grit = noise(p * 19.0 + seed * 9.0), clod = noise(p * 5.0 + seed * 31.0), open = step(0.25, fract(state.w));
		int kind = int(state.w);
		vec3 soil = kind == 6 ? vec3(0.26, 0.19, 0.105) : kind == 5 ? vec3(0.15, 0.135, 0.115) : kind == 0 ? vec3(0.044, 0.028, 0.017) : vec3(0.075, 0.068, 0.06);
		vec3 color = soil * (0.5 + 0.7 * grit + 0.35 * clod), shine = vec3(0.0);
		float roughness = 0.95, metallic = 0.0;
		if (piece.x > 2.5) color = vec3(0.010, 0.010, 0.012);
		else if (piece.x < 0.5) {
			// cracks: the border of cells, and rays out of the middle
			float long = 2.3 * clamp(state.x + 1.0, 0.0, 1.0), ray = abs(fract(atan(p.y, p.x) / PI2 * 7.0 + 0.55 * noise(p * 2.2 + seed * 17.0) + seed) - 0.5) / 7.0 * PI2 * u;
			float web = min(ray, abs(noise(p * 2.4 + seed * 23.0) - 0.5) * 0.55), crack = web - 0.045 * smoothstep(long, long * 0.35, u);
			if (open < 0.5) {
				// it shows only where soil comes through the grass, so it never has to look as the ground beside it
				bool through = clod * 0.6 + grit * 0.4 < smoothstep(0.0, 1.0, state.x) * 1.25 * smoothstep(2.3, 1.0, u);
				if (crack > 0.0 && !through) discard;
				if (crack <= 0.0) color = soil * 0.18;
			} else {
				// under a whole crust the soil shows only between the plates
				float edge = mix(1.62 + 0.25 * clod, 2.05 + 0.3 * clod, ground(kind).w > 0.0 ? smoothstep(CRUST - 0.1, CRUST + 0.15, state.y) : 1.0);
				if (u > edge + 0.12 * grit) discard;
				float m = mouth(state), deep = max(0.0, -place.y);
				if (u < m * 0.995) {
					// the cut: dark earth, loam below, roots
					vec3 wall = mix(soil, vec3(0.13, 0.07, 0.03), smoothstep(0.12, 0.3, deep) * step(float(kind), 4.5)) * (0.55 + 0.7 * grit);
					float a = atan(p.y, p.x), root = abs(noise(vec2(a * 6.0, deep * 7.0) + seed * 20.0) - 0.5);
					if (kind == 0 && deep > 0.04 && deep < 0.4 && root < 0.022) wall = vec3(0.16, 0.12, 0.075);
					color = state.y < CRUST ? soil * 0.12 : wall * exp(-4.6 * deep);
				} else color *= mix(0.7, 1.0, smoothstep(m, m + 0.15, u));
			}
		} else {
			if (floor(state.z) > 96.0) discard;
			if (piece.x < 1.5) color = cover(kind, UV * 0.0 + p * 0.55, grit, clod);
			else if (kind == 1 || kind == 4) color = vec3(0.05) * (0.6 + 0.8 * grit);
		}
#include "res://zombies/lit.gdshaderinc"
	}
}
