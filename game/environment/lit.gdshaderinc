// The body of the materials of Lit.from (lit.gd): a standard material in the light of this game.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#include "res://world/texels.gdshaderinc"

uniform sampler2D albedo_map : source_color, SAMPLING;
uniform sampler2D rough_map : hint_default_white, SAMPLING;
uniform sampler2D metal_map : hint_default_white, SAMPLING;
uniform sampler2D normal_map : hint_normal, SAMPLING;
uniform sampler2D glow_map : source_color, hint_default_white, SAMPLING;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 rough_part = vec4(0.0, 1.0, 0.0, 0.0);      // the channel of the map that counts
uniform vec4 metal_part = vec4(0.0, 0.0, 1.0, 0.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float normal_scale = 1.0;
uniform bool has_normal = false;          // uniforms and no #define: each shader more costs a Mac time (docs/modules.md)
uniform bool vertex_color = false;
uniform float cutoff = 0.5;
uniform vec3 glow = vec3(0.0);             // linear
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_move = vec2(0.0);

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
	UV = UV * uv_scale + uv_move;
}

void fragment() {
	vec4 texel = SMOOTH_TEXELS(albedo_map, UV);
	if (vertex_color) texel *= COLOR;
	vec3 color = env_linear(texel.rgb) * env_linear(albedo.rgb), bump = vec3(0.0);
	float roughness = dot(texture(rough_map, UV), rough_part) * rough, metallic = dot(texture(metal_map, UV), metal_part) * metal;
	vec3 face = normalize(game_normal);
	env_surface(game_at, face, vec4(1.0), false, color, roughness, metallic, bump);
	vec2 relief = SMOOTH_TEXELS(normal_map, UV).rg;
	if (has_normal) NORMAL = env_relief(NORMAL, VERTEX, UV, relief, normal_scale);
	if (bump != vec3(0.0)) NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * bump);
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, FRONT_FACING ? face : -face, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky);
	lamp += glow * env_linear(texture(glow_map, UV).rgb);
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
#ifdef BLEND
	ALPHA = texel.a * albedo.a;
#endif
#ifdef MASK
	ALPHA = texel.a * albedo.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
#endif
}

#include "res://world/light.gdshaderinc"
