// The guns, their modules, the charge and the grenades. FIRST_PERSON: in the own hands. PAINT: a skin of arsenal.json.
#ifdef FIRST_PERSON
#define OWN_HANDS
#endif
#include "res://world/weather.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#include "res://world/texels.gdshaderinc"
#include "res://fx/colors.gdshaderinc"
#include "res://weapons/first_person.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 glow = vec3(0.0);
uniform sampler2D glow_map : source_color, filter_linear_mipmap, hint_default_white;
uniform float rough = 1.0;
uniform float metal = 1.0;
uniform float normal_scale = 1.0;
uniform bool texels = false;          // they show near the eye: all but the things of gear.glb
uniform vec4 finish = vec4(0.0);      // linear colour, and how much it covers
uniform bool gold = false;
uniform float studio = 0.0;           // the gun on the page of the loadout: lamps of its own, and no light of the world. 0 = in the world

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
#ifdef FIRST_PERSON
	own_eye = CAMERA_POSITION_WORLD;
	POSITION = first_person((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, PROJECTION_MATRIX);
#endif
}

// Three lamps in the axes of the view: from above on the left, a weak one from the right, one from behind for the outline; a pale wall that metal mirrors.
vec3 studio_light(vec3 n, vec3 v, vec3 base, float r, float m) {
	const vec3 STUDIO_WAY[3] = { vec3(-0.45, 0.72, 0.53), vec3(0.8, 0.05, 0.6), vec3(0.25, 0.75, -0.61) };
	const vec3 STUDIO_POWER[3] = { vec3(1.5, 1.45, 1.35), vec3(0.35, 0.4, 0.48), vec3(1.2, 1.25, 1.4) };
	vec3 f0 = mix(vec3(0.04), base, m), matt = base * (1.0 - m), sum = vec3(0.0);
	float gloss = max(r * r, 0.05), sharp = 2.0 / (gloss * gloss) - 1.0;
	for (int i = 0; i < 3; i++) {
		float face = max(dot(n, STUDIO_WAY[i]), 0.0), half_way = max(dot(n, normalize(STUDIO_WAY[i] + v)), 0.0);
		sum += STUDIO_POWER[i] * face * (matt + f0 * min(pow(half_way, sharp) * (sharp + 2.0) / 8.0, 12.0));
	}
	vec3 back = reflect(-v, n);
	float wall = mix(0.06, 0.42, smoothstep(-0.3, 0.8, back.y)), rim = pow(1.0 - max(dot(n, v), 0.0), 4.0);
	return sum + matt * (0.24 + 0.14 * n.y) + (f0 + (1.0 - r) * rim * 0.3) * wall;
}

void fragment() {
	vec3 color = env_linear((texels ? NEAR_TEXELS(albedo_map, UV) : SMOOTH_TEXELS(albedo_map, UV)).rgb) * env_linear(albedo.rgb);
	vec4 orm = (texels ? NEAR_TEXELS(orm_map, UV) : SMOOTH_TEXELS(orm_map, UV));
	float roughness = orm.g * rough, metallic = orm.b * metal;
#ifdef PAINT
	// the light and dark places of the map stay: a factor alone shows nothing on a black gun
	float shade = clamp(dot(color, vec3(0.3, 0.6, 0.1)) * 5.0, 0.0, 1.0);
	color = mix(color, finish.rgb * (0.7 + 0.6 * shade), finish.a);
	metallic = gold ? 1.0 : orm.b * 0.12;
	roughness = orm.g * (gold ? 0.45 : 1.0);
#endif
	vec3 face = normalize(game_normal), bump = vec3(0.0);
#ifndef FIRST_PERSON
	env_surface(game_at, face, vec4(1.0), false, color, roughness, metallic, bump);
#endif
	NORMAL = env_relief(NORMAL, VERTEX, UV, (texels ? NEAR_TEXELS(normal_map, UV) : SMOOTH_TEXELS(normal_map, UV)).rg, normal_scale);
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, FRONT_FACING ? face : -face, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky);
	lamp += env_linear((texels ? NEAR_TEXELS(glow_map, UV) : texture(glow_map, UV)).rgb) * glow;
	if (studio > 0.0) {
		lamp = studio * studio_light(NORMAL, VIEW, color, roughness, metallic);
		color = vec3(0.0);
		metallic = 0.0;
		roughness = 1.0;
		sky = 0.0;
	}
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
}

#include "res://world/light.gdshaderinc"
