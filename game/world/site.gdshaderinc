// The materials of the buildings: one code for each render state (BLEND, MASK, two sides), because the browser needs about a
// second for each other code. What differs between materials is a uniform. WHOLE: an opaque material of a house without holes,
// while the ground is whole: a code with `discard` runs also in the depth and shadow passes, 1 ms of a frame.
//
// CUSTOM0: a leaf of a door or a pane: [door + 1, lid, pane + 1]; a shard: its number; a part of a fallen balcony: its place
// before the fall. CUSTOM1.x: how holes cut the vertex, 1000 x kind + base + 500 (web/src/destruction/plans.js); a plant or a
// manhole: CUSTOM1.xy = the place of its middle, it goes with the ground under it.
#define HOUSE
#include "res://world/holes.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"

const int STATIC = 0, PART = 1, PROP = 2, LOOSE = 3, SHARDS = 4, FALLEN = 5;      // Site.Role
uniform int role = 0;
uniform bool pixels = false;         // the texels show near the eye
uniform bool relief_on = false;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float normal_scale = 1.0;
uniform float cutoff = 0.5;
uniform vec3 crater_tone = vec3(0.062, 0.044, 0.031);
// PART: row 0: the hinge and the angle of each door; row 1: its axis, and 1 = the leaf is gone; row 2: x = 1: the pane is gone;
// row 3: how far a leaf lies from its hinge (a blast tore it off). SHARDS: row 0: the place of a shard, its size; row 1: its turn.
uniform sampler2D parts : filter_nearest, repeat_disable;

varying vec3 game_at;
varying vec3 game_normal;
varying vec3 hole_at;                // FALLEN: before the fall, in the frame of the house
varying vec3 hole_normal;
varying vec2 hole_cell;

void vertex() {
	if (role == PART) {
		int door = int(CUSTOM0.x + 0.5) - 1, pane = int(CUSTOM0.z + 0.5) - 1;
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
	if (role == PROP) {
		if (crater_on > 0.5 && crater_at(CUSTOM1.xy).g > 0.5) VERTEX = vec3(0.0);
	} else hole_cell = vec2(floor(CUSTOM1.x / 1000.0), mod(CUSTOM1.x, 1000.0) - 500.0);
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
	vec2 at = uv;
	if (pixels) {
		vec2 size = vec2(textureSize(albedo_map, 0));
		at = (floor(uv * size) + 0.5) / size;
	}
	return textureGrad(albedo_map, at, dFdx(uv), dFdy(uv));
}

void fragment() {
	float soot = 1.0, cover = 0.0;
#ifndef WHOLE
	if (role != PROP && role != LOOSE && role != SHARDS && holed(hole_at, hole_normal, hole_cell, role == FALLEN, soot, cover)) discard;
#endif
	vec4 texel = texel_at(UV) * albedo * vec4(COLOR.rgb, 1.0);
	vec4 orm = texture(orm_map, UV);
	float roughness = orm.g * rough;
	texel.rgb = (cover > 0.0 ? mix(texel.rgb, thrown(game_at, crater_tone), cover) : texel.rgb) * soot;
	weather(game_at, game_normal, texel.rgb, roughness);
	ALBEDO = texel.rgb;
	EMISSION = lamplight(game_at, game_normal, texel.rgb);
	ROUGHNESS = roughness;
	METALLIC = orm.b * metal;
	if (relief_on) {
		NORMAL_MAP = texture(normal_map, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
#ifdef BLEND
	ALPHA = texel.a;
#endif
#ifdef MASK
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
#endif
}
