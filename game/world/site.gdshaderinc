// The materials of the buildings: one code for each render state (BLEND, MASK, two sides), because the browser needs about a
// second for each other code. What differs between materials is a uniform.
//
// CUSTOM0: a shard: its number; a part of a fallen balcony: its place
// before the fall. CUSTOM1.x: how holes cut the vertex, 1000 x kind + base + 500 (web/src/destruction/plans.js),
// .y: a leaf of a door and its pane: door + 1 + 4096 x (pane + 1); a plant or a
// manhole: CUSTOM1.xy = the place of its middle, it goes with the ground under it.
#define HOUSE
#include "res://world/holes.gdshaderinc"
#include "res://world/texels.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
// A pane (BLEND) is no drive, and with this picture it would have 10 textures: on a card with 16 for a program its last one takes the unit of
// the depth, and smoke behind the pane has straight cuts (tests/texture_units.gd).
#ifndef BLEND
#define DRIVE_WEAR
#endif
#include "res://world/weather.gdshaderinc"
#ifdef MIRROR      // the puddles show what is near (option `ssr`)
#include "res://world/mirror.gdshaderinc"
#endif

#ifdef MASK
#include "res://plants/veil.gdshaderinc"
uniform bool leaves = false;         // of the willows at the pond (pond.js of the old game): cards with one face and the normals of a round crown
uniform bool one_side = false;       // each cut-out thing has the same render state: this is `cull_back`
#define LIGHT_WRAP (leaves ? 0.2 : 0.0)
#define BOTH_SAME leaves
#else
#define BOTH_SAME false
#endif

const int STATIC = 0, PART = 1, PROP = 2, LOOSE = 3, SHARDS = 4, FALLEN = 5;      // Site.Role
uniform int role = 0;
uniform bool pixels = false;         // a carpet: the texels show at each distance
uniform bool texels = false;         // they show near the eye
uniform bool relief_on = false;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float normal_scale = 1.0;
uniform float cutoff = 0.5;
uniform bool packed_rough = false;       // the blue channel of the normal map is the roughness (k16_nr)
uniform vec3 glow = vec3(0.0);             // a light of its own (linear)
uniform bool waves = false;          // corrugated sheets: the mesh has each wave
uniform float bump_on = 1.0;              // the option `bump` of the graphics
uniform vec3 crater_tone = vec3(0.062, 0.044, 0.031);
// PART: row 0: the hinge and the angle of each door; row 1: its axis, and 1 = the leaf is gone; row 2: x = 1: the pane is gone;
// row 3: how far a leaf lies from its hinge (a blast tore it off). SHARDS: row 0: the place of a shard, its size; row 1: its turn.
// A mirror is ground that stays where it is (site.gd, `set_mirror`). It is drawn after the opaque things, and without this picture it has 9 textures, as a pane.
#ifndef MIRROR
uniform sampler2D parts : filter_nearest, repeat_disable;
#endif

varying vec3 game_at;
varying vec3 game_normal;
varying vec3 hole_at;                // FALLEN: before the fall, in the frame of the house
varying vec3 hole_normal;
varying vec2 hole_cell;

void vertex() {
#ifndef MIRROR
	if (role == PART) {
		int leaf = int(CUSTOM1.y + 0.5), door = (leaf & 4095) - 1, pane = (leaf >> 12) - 1;
		if (door >= 0) {
			vec4 hinge = texelFetch(parts, ivec2(door, 0), 0), axis = texelFetch(parts, ivec2(door, 1), 0);
			float s = sin(hinge.w), c = cos(hinge.w);
			vec3 v = VERTEX - hinge.xyz;
			VERTEX = hinge.xyz + texelFetch(parts, ivec2(door, 3), 0).xyz + v * c + cross(axis.xyz, v) * s + axis.xyz * dot(axis.xyz, v) * (1.0 - c);
			NORMAL = NORMAL * c + cross(axis.xyz, NORMAL) * s + axis.xyz * dot(axis.xyz, NORMAL) * (1.0 - c);
			if (axis.w > 0.5) VERTEX = hinge.xyz;
		}
		if (pane >= 0 && texelFetch(parts, ivec2(pane, 2), 0).x > 0.5) VERTEX = vec3(0.0);
	} else if (role == SHARDS) {
		int shard = int(CUSTOM0.x + 0.5);
		vec4 place = texelFetch(parts, ivec2(shard, 0), 0), q = texelFetch(parts, ivec2(shard, 1), 0);
		VERTEX = place.xyz + place.w * (VERTEX + 2.0 * cross(q.xyz, cross(q.xyz, VERTEX) + q.w * VERTEX));
		NORMAL += 2.0 * cross(q.xyz, cross(q.xyz, NORMAL) + q.w * NORMAL);
	}
#endif
	if (role == PROP) {
		if (crater_on > 0.5 && crater_at(CUSTOM1.xy).g > 0.5) VERTEX = vec3(0.0);
	} else hole_cell = vec2(floor(CUSTOM1.x / 1000.0), mod(CUSTOM1.x, 1000.0) - 500.0);
#ifdef MASK
	if (leaves && !IN_SHADOW_PASS) {      // the lower end of a card sways; the shadow maps keep the cards at rest
		float hang = UV.y * UV.y, ph = dot(VERTEX.xz, vec2(0.37, 0.61)), wind = 0.35 + 0.65 * env_state.y;
		float s = sin(env_state.x * 1.3 + ph) * 0.6 + sin(env_state.x * 2.9 + ph * 1.7) * 0.25;
		VERTEX.xz += vec2(0.8, 0.6) * (s * wind * 0.28 * hang);
		VERTEX.y += abs(s) * wind * 0.04 * hang;
	}
#endif
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
	hole_at = game_at;
	hole_normal = game_normal;
	if (role == FALLEN) {
		hole_at = CUSTOM0.xyz;
		hole_normal = NORMAL;
		hole_cell = vec2(1.0, -500.0);
	}
}

vec4 texel_at(vec2 uv) {
	if (pixels) {
		vec2 size = vec2(textureSize(albedo_map, 0));
		return textureGrad(albedo_map, (floor(uv * size) + 0.5) / size, dFdx(uv), dFdy(uv));
	}
	return texels ? NEAR_TEXELS(albedo_map, uv) : SMOOTH_TEXELS(albedo_map, uv);
}

varying vec3 lit_face;      // the normal without the relief, for light()
#ifdef MASK
#define LIT_FACE (leaves ? LIGHT : lit_face)      // the leaves let the light through
#else
#define LIT_FACE lit_face
#endif

void fragment() {
#ifdef MASK
	if (one_side && !FRONT_FACING && !IN_SHADOW_PASS) discard;      // in a shadow map the sides of a card are one
	if (leaves && !IN_SHADOW_PASS && dither(FRAGCOORD.xy) < veil(VERTEX)) discard;
#endif
	float soot = 1.0, cover = 0.0;
	if (role != PROP && role != LOOSE && role != SHARDS && holed(hole_at, hole_normal, hole_cell, role == FALLEN, soot, cover)) discard;
	vec4 texel = texel_at(UV);
	vec3 color = env_linear(texel.rgb) * env_linear(albedo.rgb), face = normalize(game_normal), bump = vec3(0.0), grain = vec3(0.5);
	float alpha = texel.a * albedo.a;
#ifdef MASK
	if (leaves) {      // more alpha for each mip level: a far crown keeps its leaves
		vec2 wide = fwidth(UV * vec2(textureSize(albedo_map, 0)));
		alpha = texel.a * (1.0 + max(0.0, log2(max(max(wide.x, wide.y), 1e-6))) * 0.22);
	}
#endif
	vec4 orm = texels ? NEAR_TEXELS(orm_map, UV) : SMOOTH_TEXELS(orm_map, UV);
	float roughness = orm.g * rough, metallic = orm.b * metal;
	if (relief_on) {
		grain = (texels ? NEAR_TEXELS(normal_map, UV) : SMOOTH_TEXELS(normal_map, UV)).rgb;
		if (packed_rough) roughness = clamp(roughness * 2.0 * grain.b, 0.03, 1.0);
	}
	bool colored = true;
#ifdef MASK
	if (leaves) {
		roughness = rough;
		metallic = 0.0;
		colored = false;
	}
#endif
#ifdef MASK
	// the engine asks this only at the end: the clear part of each card took the weather and the lamps first, and the willow at the pond has many cards
	// one behind the other. All pictures that need the mip level are read before.
	if (alpha < cutoff) discard;
#endif
	float puddle = env_surface(game_at, face, COLOR, colored, color, roughness, metallic, bump);
	if (cover > 0.0) color = mix(color, thrown(game_at, crater_tone), cover);
	color *= soot;
	vec3 n = NORMAL;
#ifdef MASK
	if (BOTH_SAME && !FRONT_FACING) n = -n;      // the engine turned it: both sides of a leaf card have the light of the crown
#endif
	if (waves) {
		// far away a pixel has more than one wave: each took the light of a random side, and the roof had rows of white dashes
		vec2 across = normalize(face.xz + vec2(1e-5, 0.0));
		float wide = max(abs(dot(dFdx(game_at).xz, across)), abs(dot(dFdy(game_at).xz, across)));      // m of a pixel across the waves of 0.15 m
		face = normalize(mix(face, vec3(0.0, sign(face.y), 0.0), step(0.5, abs(face.y)) * smoothstep(0.02, 0.06, wide)));
		n = mat3(VIEW_MATRIX) * face;      // also from below: in the step of 4 cm between two roofs the dark side of a sheet was a row of black dashes
	}
	lit_face = n;
	if (relief_on) n = env_relief(n, VERTEX, UV, grain.rg, normal_scale * bump_on * (1.0 - puddle));
	if (bump != vec3(0.0)) n = normalize(n + mat3(VIEW_MATRIX) * bump);
	NORMAL = n;
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, FRONT_FACING || waves || BOTH_SAME ? face : -face, to_game * n, to_game * VIEW, color, roughness, metallic, sky) + glow;
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
#ifdef MIRROR
	if (!ONLY_DEPTH && puddle > 0.02) {
		vec3 ray = reflect(-VIEW, NORMAL);
		if ((to_game * ray).y > 0.0) {
			vec4 seen = mirror(VERTEX + NORMAL * 0.02, ray, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, BOOST, 0.15, 1.3, 16, vec2(20.0, 32.0));
			RADIANCE = vec4(seen.rgb, max(RADIANCE.a, seen.a * puddle));
		}
	}
#endif
#ifdef BLEND
	ALPHA = alpha;
#endif
#ifdef MASK
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
#endif
}

#include "res://world/light.gdshaderinc"
