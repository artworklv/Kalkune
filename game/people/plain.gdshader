shader_type spatial;
// A thing without a picture: one colour in the light of the world.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0);
uniform float rough = 0.85;
uniform float metal = 0.0;
uniform float glow = 0.0;

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 albedo = color.rgb;
	float roughness = rough;
	weather(game_at, game_normal, albedo, roughness);
	ALBEDO = albedo;
	ROUGHNESS = roughness;
	METALLIC = metal;
	EMISSION = lamplight(game_at, game_normal, albedo) + color.rgb * glow;
}
