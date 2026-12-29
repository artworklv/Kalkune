// The skin, the clothes and the hair of a body. HAIR: soft cards; ARMS: the first-person arms, drawn over the world.
#ifdef ARMS
#define OWN_HANDS
#endif
#include "res://world/lamplight.gdshaderinc"
#include "res://world/texels.gdshaderinc"
#include "res://world/weather.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);            // linear
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float normal_scale = 1.0;
uniform bool has_normal = false;
// the wounds of this body (wounds.gd), in the UV space of the mesh; sRGB with a premultiplied alpha
uniform sampler2D wounds : hint_default_transparent, filter_linear, repeat_enable;

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
#ifdef ARMS
	own_eye = CAMERA_POSITION_WORLD;
#endif
#ifdef OVER_WORLD
	POSITION = first_person((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, PROJECTION_MATRIX);
#elif defined(ARMS)
	Z_CLIP_SCALE = 0.1;
#endif
}

void fragment() {
	vec4 texel = NEAR_TEXELS(albedo_map, UV);
#ifdef ARMS
	// a sleeve is open at the shoulder, beside the eye: its inside is plain cloth in a dim light, not the black straps of the outside
	if (!FRONT_FACING) texel.rgb = textureLod(albedo_map, UV, 6.0).rgb;
#endif
	float roughness = rough, metallic = metal;
	vec4 orm = NEAR_TEXELS(orm_map, UV);
	roughness *= orm.g;
	metallic *= orm.b;
#ifndef HAIR
	vec4 wound = texture(wounds, UV);
	texel.rgb = mix(texel.rgb, wound.rgb / max(wound.a, 0.004), wound.a);
	roughness = mix(roughness, 0.3, wound.a * 0.8);
#endif
	vec3 color = env_linear(texel.rgb) * tint, face = normalize(game_normal), bump = vec3(0.0);
#ifndef ARMS
	env_surface(game_at, face, vec4(1.0), false, color, roughness, metallic, bump);
#endif
	vec2 relief = NEAR_TEXELS(normal_map, UV).rg;
	if (has_normal) NORMAL = env_relief(NORMAL, VERTEX, UV, relief, normal_scale);
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, FRONT_FACING ? face : -face, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky);
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
#ifdef ARMS
	if (!FRONT_FACING) IRRADIANCE.rgb = env_ambient(vec3(0.0, 1.0, 0.0), wx_part) * sky * 1.6;
#endif
#ifdef HAIR
	if (texel.a < 0.02) discard;
	ALPHA = texel.a;
#endif
}

#include "res://world/light.gdshaderinc"
