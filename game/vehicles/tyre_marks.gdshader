shader_type spatial;
render_mode depth_draw_never, specular_disabled, cull_disabled;
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"

uniform sampler2D tread : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float clock = 0.0;
uniform vec2 life = vec2(180.0, 40.0);    // s, and how long it fades

varying vec3 at_game;
varying vec3 at_normal;
varying float left;

void vertex() {
	at_game = VERTEX;
	at_normal = NORMAL;
	left = clamp((life.x - (clock - UV2.x)) / life.y, 0.0, 1.0);
	// nearer to the eye by a part of its distance: no fight with the ground
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z += 0.0003 * POSITION.w;
}

void fragment() {
	vec3 color = COLOR.rgb;
	float a = COLOR.a * left * texture(tread, UV).r;
#ifdef WEATHER_INC
	float roughness = 0.8, metallic = 0.0, sky;
	vec3 bump = vec3(0.0);
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(at_game, normalize(at_normal), to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky);
	ENV_OUTPUT(at_game, color, roughness, metallic, sky, lamp)
#else
	ALBEDO = max(1.055 * pow(color, vec3(0.416666667)) - 0.055, vec3(0.0));
	ROUGHNESS = 0.8;
#endif
	ALPHA = a;
}

#ifdef WEATHER_INC
#include "res://world/light.gdshaderinc"
#endif
