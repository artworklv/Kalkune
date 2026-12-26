shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Bullet holes, stains, scorch and pits. An instance shows the tile INSTANCE_CUSTOM.x of the atlas (4 x 4); a pit
// has the uv of its own mesh (`tiled` = false).
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"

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
	vec4 texel = texture(albedo_map, UV);
	float roughness = rough;
	weather(game_at, game_normal, texel.rgb, roughness);
	ALBEDO = texel.rgb;
	EMISSION = lamplight(game_at, game_normal, texel.rgb);
	ALPHA = texel.a;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = depth_scale;
}
