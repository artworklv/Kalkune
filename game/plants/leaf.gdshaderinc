// What the shaders of the trees and the grass share: the lamps and the light of the sky for each vertex, the turn of a tree
// that leans or lies, the wind, and a light() for leaves. Cheap in the fragment: 1 or 2 textures.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#include "res://world/texels.gdshaderinc"
#include "res://plants/veil.gdshaderinc"

varying vec3 soft;                        // the light of the sky and the lamps, linear
varying vec4 mist;                        // the fog
varying flat float back;                  // the light of the sun through the leaves, for an eye that looks against it

#ifdef TREE
const vec2 SWAP_CLOSE = vec2(40.0, 48.0);      // m: from the near tree to its picture
const float SCOPE_ZOOM = 2.0;
uniform float kind_h[16];
uniform float kind_r[16];
uniform float kind_trans[16];
const vec3 THROUGH = vec3(1.15, 1.0, 0.45);

// `fall` (COLOR of the instance) = the turn (rad) towards x and z, the height where it begins, the length of the bow (m).
// trunk_point of trees.gd is the same rule.
vec3 turned(vec3 v, float a, vec4 fall) {
	float full = length(fall.xy);
	if (full < 1e-4) return v;
	vec2 d = fall.xy / full;
	float q = dot(v.xz, d), c = cos(a) - 1.0, s = sin(a);
	return v + vec3(d.x, 0.0, d.y) * (q * c + v.y * s) + vec3(0.0, v.y * c - q * s, 0.0);
}
float turn_at(float y, vec4 fall) { return length(fall.xy) * clamp((y - fall.z) / max(fall.w, 0.01), 0.0, 1.0); }
vec3 bent(vec3 p, vec4 fall) {
	float full = length(fall.xy);
	if (full < 1e-4 || p.y <= fall.z) return p;
	vec2 d = fall.xy / full;
	float len = max(fall.w, 0.01), k = full / len, a = turn_at(p.y, fall), over = max(p.y - fall.z - len, 0.0), q = dot(p.xz, d);
	float along = (1.0 - cos(a)) / k + over * sin(a) + q * cos(a), up = fall.z + sin(a) / k + over * cos(a) - q * sin(a);
	return vec3(p.x + d.x * (along - q), up, p.z + d.y * (along - q));
}
// the whole tree in the wind; y = the height above the foot, h = the height of the tree
vec2 sway(float y, float h, float hash, vec4 fall) {
	float t = max(y, 0.0) / h;
	return env_wind.xy * env_wind.z * 0.25 * t * t * max(0.0, 1.0 - length(fall.xy)) * sin(env_state.x * 0.8 + 6.283 * hash);
}
// each tree has its own tone; a wet tree is darker
vec3 tone_of(float trans, float hash) {
	return mix(vec3(1.0), mix(vec3(0.88, 0.92, 0.85), vec3(1.10, 1.05, 1.0), hash), trans > 0.5 ? 1.0 : 0.5) * (1.0 - 0.2 * env_state.z);
}
// The distance of a tree with the middle `mid` and the half width `room`: down a magnifying sight a tree in its field counts as nearer.
// The near parts and the picture both ask it, so at each pixel there is one of them. `_place` of trees.gd is the same rule.
float tree_far(vec3 mid, vec3 eye, vec3 ahead, float room) {
	float d = distance(mid, eye), along = dot(mid - eye, ahead), r = along * plant_view.x + room;
	return plant_view.x > 0.0 && along > 0.0 && d * d - along * along < r * r ? d / SCOPE_ZOOM : d;
}
// half the width of a tree: its crown and its lean
float tree_room(mat3 m, float r, float h) {
	return r * length(m[0]) + 0.5 * h * length(m[1].xz) / max(m[1].y, 1e-3);
}
// the part of the picture (0 = the near tree, 1 = its picture) at the distance d of the middle of the tree
float far_part(float d) {
	vec2 swap = plant_view.y > 0.5 ? vec2(-2.0, -1.0) : SWAP_CLOSE;
	return clamp((d - swap.x) / (swap.y - swap.x), 0.0, 1.0);
}
#endif

// the sky on leaves: they stand in all directions, so all of them see its upper half
vec3 leaf_sky(float up) { return env_sky_up + env_hemi_up * (0.65 + 0.35 * up); }

// the light of the lamps with the cap of lights.js for a middle albedo
vec3 lamps_on(vec3 p) {
	vec3 lamp = lamp_yard(p) * 0.318310;
	float top = 0.4 * max(lamp.r, max(lamp.g, lamp.b));
	return top > 0.6 ? lamp * (0.6 + 0.6 * (1.0 - exp((0.6 - top) / 0.6))) / top : lamp;
}

#define LEAF_OUTPUT(color, light) { vec3 leaf_color = color, leaf_light = leaf_color * (light); \
	ALBEDO = env_srgb(leaf_color); EMISSION = env_srgb(leaf_light); ROUGHNESS = 1.0; SPECULAR = 0.0; FOG = mist; \
	lit_base = mix(leaf_light, mist.rgb, mist.a); lit_clear = 1.0 - mist.a; }

// `leaf_sun` = the part of the sun that a surface takes: written by the fragment (its normal is not the one of a triangle)
varying vec3 leaf_sun;
void light() {
	float shade = LIGHT_IS_DIRECTIONAL ? mix(LEAF_SHADE, 1.0, ATTENUATION) : ATTENUATION;
	vec3 sum = ALBEDO * LIGHT_COLOR * shade * 0.318310 * leaf_sun;
	if (SPECULAR_AMOUNT < 0.75) SPECULAR_LIGHT += sum;
	else {      // see light.gdshaderinc
		vec3 before = lit_base * BOOST, step_up = env_srgb(before + sum * lit_clear * BOOST) - env_srgb(before);
		SPECULAR_LIGHT += pow((step_up + 0.055) / 1.055, vec3(2.4)) * step(vec3(1e-5), step_up) / max(lit_clear * BOOST, 1e-4);
	}
}
