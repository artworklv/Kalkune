shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Bullet holes, stains, scorch and pits. An instance shows the tile INSTANCE_CUSTOM.x of the atlas (4 x 4); a pit
// has the uv of its own mesh (`tiled` = false).
#include "res://world/weather.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#include "res://world/texels.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool tiled = true;
uniform float depth_scale = 1.0;
uniform float rough = 0.85;

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	if (tiled) UV = (UV + vec2(mod(INSTANCE_CUSTOM.x, 4.0), floor(INSTANCE_CUSTOM.x / 4.0))) * 0.25;
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// toward the eye: the wall behind has the same depth far away. The 0.025 m: thin claddings (the brick between the street
	// doors, 0.018 m) stand before the solid wall that stops a bullet
	vec3 view = (VIEW_MATRIX * vec4(game_at, 1.0)).xyz;
	view *= 1.0 - 0.0012 - 0.00002 * length(view) - 0.025 / max(length(view), 0.25);
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
}

void fragment() {
	vec4 texel = SMOOTH_TEXELS(albedo_map, UV);
	vec3 color = env_linear(texel.rgb), face = normalize(game_normal), bump = vec3(0.0);
	float roughness = rough, metallic = 0.0;
	env_surface(game_at, face, vec4(1.0), false, color, roughness, metallic, bump);
	NORMAL = env_relief(NORMAL, VERTEX, UV, texture(normal_map, UV).rg, depth_scale);
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, face, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky);
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
	ALPHA = texel.a;
}

#include "res://world/light.gdshaderinc"
