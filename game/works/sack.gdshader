shader_type spatial;
render_mode specular_occlusion_disabled;
// The sacks of the walls, one by one or a whole piece from far (sacks.gd). An instance of a MultiMesh has 4 numbers in INSTANCE_CUSTOM,
// each a plain value: x = tone (-1..1 = 12 % darker or lighter), y = dirt from below, z = sag, w = wear (0..1). Without a MultiMesh all are 0.
#include "res://world/weather.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#include "res://world/texels.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D packed_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;      // hollow, roughness, where the cloth wears
uniform float half_length = 0.27;         // m: the ends of a sack hang down from its middle
uniform float droop = 0.05;               // m at the ends with sag 1; 0 for a whole piece
uniform float dirt_top = 0.16;            // m: the dirt ends here

const float WET_ROUGH = 0.70;
const vec3 SOIL = vec3(0.105, 0.078, 0.048);

varying vec3 game_at;
varying vec3 game_normal;
varying float low;                        // 1 at the ground, 0 above the dirt
varying flat vec3 sort;                   // tone, dirt, wear

void vertex() {
	float bend = droop * INSTANCE_CUSTOM.z / (half_length * half_length);
	NORMAL = normalize(vec3(NORMAL.x + 2.0 * bend * VERTEX.x * NORMAL.y, NORMAL.yz));
	low = 1.0 - VERTEX.y / dirt_top;
	VERTEX.y -= bend * VERTEX.x * VERTEX.x;
	sort = INSTANCE_CUSTOM.xyw;
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 packed = NEAR_TEXELS(packed_map, UV).rgb;
	vec3 color = env_linear(NEAR_TEXELS(albedo_map, UV).rgb) * (1.0 + 0.12 * sort.x);
	// worn cloth is pale, and its threads are torn in the dark places between them
	float worn = sort.z * smoothstep(0.25, 0.75, packed.b);
	color = mix(color, vec3(dot(color, vec3(0.3, 0.6, 0.1))) * vec3(1.30, 1.14, 0.86), 0.5 * worn);
	color *= 1.0 - 0.45 * sort.z * (1.0 - packed.r);
	float soil = sort.y * smoothstep(0.0, 0.7, low + 0.5 * (0.5 - packed.b));
	color = mix(color, SOIL, 0.75 * soil);
	vec3 face = normalize(game_normal), bump = vec3(0.0);
	float dry = packed.g, roughness = dry, metallic = 0.0;
	env_surface(game_at, face, vec4(1.0), false, color, roughness, metallic, bump);
	// burlap drinks the rain: darker than stone (0.55 for 0.64) and never a mirror
	float wet = clamp((1.0 - roughness / max(dry, 0.01)) / 0.58, 0.0, 1.0);
	color *= mix(1.0, 0.86, wet);
	roughness = mix(dry, WET_ROUGH, wet);
	NORMAL = env_relief(NORMAL, VERTEX, UV, NEAR_TEXELS(normal_map, UV).rg, 1.0);
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, face, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky);
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
}

#include "res://world/light.gdshaderinc"
