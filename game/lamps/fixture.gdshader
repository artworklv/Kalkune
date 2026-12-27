shader_type spatial;
render_mode cull_disabled, specular_occlusion_disabled;
// A part of the lamps, switches and panels: a MultiMesh. INSTANCE_CUSTOM: x = the glass shines (0..1), y = 0: not there,
// z = the turn of a key or a leaf (rad).
#define LAMP_FIXTURE
#include "res://world/lamplight.gdshaderinc"
#include "res://world/texels.gdshaderinc"
#include "res://world/weather.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap;
uniform sampler2D glow_map : source_color, filter_linear_mipmap;
uniform sampler2D orm_map : filter_linear_mipmap;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 glow = vec3(0.0);            // linear
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float cutoff = 0.0;
uniform vec3 axis = vec3(0.0);
varying vec3 at;
varying vec3 face;
varying flat float shines;

void vertex() {
	float s = sin(INSTANCE_CUSTOM.z), c = cos(INSTANCE_CUSTOM.z);
	VERTEX = VERTEX * c + cross(axis, VERTEX) * s + axis * dot(axis, VERTEX) * (1.0 - c);
	NORMAL = NORMAL * c + cross(axis, NORMAL) * s + axis * dot(axis, NORMAL) * (1.0 - c);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = mat3(MODEL_MATRIX) * NORMAL;
	shines = INSTANCE_CUSTOM.x;
	if (INSTANCE_CUSTOM.y < 0.5) POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	else POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
}

void fragment() {
	vec4 texel = NEAR_TEXELS(albedo_map, UV);
	if (texel.a * albedo.a < cutoff) discard;
	vec3 color = env_linear(texel.rgb) * env_linear(albedo.rgb);
	vec4 orm = NEAR_TEXELS(orm_map, UV);
	float r = orm.g * rough, m = orm.b * metal, sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 f = normalize(FRONT_FACING ? face : -face);
	vec3 lamp = lamp_surface(at, f, to_game * NORMAL, to_game * VIEW, color, r, m, sky) + env_linear(NEAR_TEXELS(glow_map, UV).rgb) * glow * step(0.3, shines);
	ENV_OUTPUT(at, color, r, m, sky, lamp)
#ifdef BLEND
	ALPHA = texel.a * albedo.a;
#endif
}

#include "res://world/light.gdshaderinc"
