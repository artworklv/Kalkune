// The materials of the buildings. PART: the leaves of the doors and the panes; CUSTOM0 = [door + 1, lid, pane + 1].
#include "res://world/holes.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"

uniform sampler2D albedo_map : source_color, SAMPLING;
uniform sampler2D orm_map : SAMPLING;
uniform sampler2D normal_map : hint_normal, SAMPLING;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float normal_scale = 1.0;
uniform float cutoff = 0.5;

#ifdef PART
// row 0: the hinge and the angle of each door; row 1: its axis, and 1 = the leaf is gone; row 2: x = 1: the pane is gone
uniform sampler2D parts : filter_nearest, repeat_disable;
#endif

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
#ifdef PART
	int door = int(CUSTOM0.x + 0.5) - 1, pane = int(CUSTOM0.z + 0.5) - 1;
	if (door >= 0) {
		vec4 hinge = texelFetch(parts, ivec2(door, 0), 0), axis = texelFetch(parts, ivec2(door, 1), 0);
		float s = sin(hinge.w), c = cos(hinge.w);
		vec3 v = VERTEX - hinge.xyz;
		VERTEX = hinge.xyz + v * c + cross(axis.xyz, v) * s + axis.xyz * dot(axis.xyz, v) * (1.0 - c);
		NORMAL = NORMAL * c + cross(axis.xyz, NORMAL) * s + axis.xyz * dot(axis.xyz, NORMAL) * (1.0 - c);
		if (axis.w > 0.5) VERTEX = hinge.xyz;
	}
	if (pane >= 0 && texelFetch(parts, ivec2(pane, 2), 0).x > 0.5) VERTEX = vec3(0.0);
#endif
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	float soot = 1.0;
	if (holed(game_at, game_normal, -1.0, soot)) discard;
	vec4 texel = texture(albedo_map, UV) * albedo;
#ifdef VERTEX_COLOR
	texel.rgb *= COLOR.rgb;
#endif
	vec4 orm = texture(orm_map, UV);
	float roughness = orm.g * rough;
	texel.rgb *= soot;
	weather(game_at, game_normal, texel.rgb, roughness);
	ALBEDO = texel.rgb;
	EMISSION = lamplight(game_at, game_normal, texel.rgb);
	ROUGHNESS = roughness;
	METALLIC = orm.b * metal;
#ifdef HAS_NORMAL
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
#endif
#ifdef BLEND
	ALPHA = texel.a;
#endif
#ifdef MASK
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
#endif
}
