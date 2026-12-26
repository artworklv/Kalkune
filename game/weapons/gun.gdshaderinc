// The guns, their modules, the charge and the grenades. FIRST_PERSON: in the own hands. PAINT: a skin of arsenal.json.
#include "res://world/lamplight.gdshaderinc"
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
uniform vec4 paint = vec4(0.0);      // linear colour, and how much it covers
uniform bool gold = false;

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
#ifdef FIRST_PERSON
	POSITION = first_person((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, PROJECTION_MATRIX);
#endif
}

void fragment() {
	vec3 color = texture(albedo_map, UV).rgb * albedo.rgb;
	vec4 orm = texture(orm_map, UV);
	ROUGHNESS = orm.g * rough;
	METALLIC = orm.b * metal;
#ifdef PAINT
	// the light and dark places of the map stay: a factor alone shows nothing on a black gun
	vec3 bare = to_linear(color);
	float shade = clamp(dot(bare, vec3(0.3, 0.6, 0.1)) * 5.0, 0.0, 1.0);
	color = to_srgb(mix(bare, paint.rgb * (0.7 + 0.6 * shade), paint.a));
	METALLIC = gold ? 1.0 : orm.b * 0.12;
	ROUGHNESS = orm.g * (gold ? 0.45 : 1.0);
#endif
	ALBEDO = color;
	EMISSION = lamplight(game_at, game_normal, color) + to_srgb(to_linear(texture(glow_map, UV).rgb) * glow);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
}
