shader_type spatial;
render_mode specular_occlusion_disabled;
// A thing without a picture: one colour in the light of the world.
#include "res://zombies/light.gdshaderinc"

uniform vec4 tone : source_color = vec4(1.0);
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
	vec3 color = PAINT(tone.rgb), shine = color * glow;
	float roughness = rough, metallic = metal;
#include "res://zombies/lit.gdshaderinc"
}
