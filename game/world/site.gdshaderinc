// The materials of the buildings. PART: the leaves of the doors and the panes; CUSTOM0 = [door + 1, lid, pane + 1].
#include "res://world/holes.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#define DRIVE_WEAR
#include "res://world/weather.gdshaderinc"
#ifdef MIRROR      // the puddles show what is near (option `ssr`)
#include "res://world/mirror.gdshaderinc"
#endif

uniform sampler2D albedo_map : source_color, SAMPLING;
uniform sampler2D orm_map : SAMPLING;
uniform sampler2D normal_map : hint_normal, SAMPLING;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float normal_scale = 1.0;
uniform float cutoff = 0.5;
uniform bool packed_rough = false;       // the blue channel of the normal map is the roughness (k16_nr)
uniform vec3 glow = vec3(0.0);             // a light of its own (linear)
uniform float bump_on = 1.0;              // the option `bump` of the graphics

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
	vec4 texel = texture(albedo_map, UV);
	vec3 color = env_linear(texel.rgb) * env_linear(albedo.rgb);
	float alpha = texel.a * albedo.a;
	vec4 orm = texture(orm_map, UV);
	float roughness = orm.g * rough, metallic = orm.b * metal, relief = normal_scale * bump_on;
	vec3 face = normalize(game_normal), bump = vec3(0.0);
#ifdef HAS_NORMAL
	vec3 grain = texture(normal_map, UV).rgb;
	if (packed_rough) roughness = clamp(roughness * 2.0 * grain.b, 0.03, 1.0);
#endif
#ifdef VERTEX_COLOR
	float puddle = env_surface(game_at, face, COLOR, true, color, roughness, metallic, bump);
#else
	float puddle = env_surface(game_at, face, vec4(1.0), false, color, roughness, metallic, bump);
#endif
	color *= soot;
	vec3 n = NORMAL;
#ifdef HAS_NORMAL
	n = env_relief(NORMAL, VERTEX, UV, grain.rg, relief * (1.0 - puddle));
#endif
	if (bump != vec3(0.0)) n = normalize(n + mat3(VIEW_MATRIX) * bump);
	NORMAL = n;
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, FRONT_FACING ? face : -face, to_game * n, to_game * VIEW, color, roughness, metallic, sky) + glow;
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
#ifdef MIRROR
	if (puddle > 0.02) {
		vec3 ray = reflect(-VIEW, NORMAL);
		if ((to_game * ray).y > 0.0) {
			vec4 seen = mirror(VERTEX + NORMAL * 0.02, ray, PROJECTION_MATRIX, INV_PROJECTION_MATRIX, EXPOSURE, 0.15, 1.3, 16, vec2(20.0, 32.0));
			RADIANCE = vec4(seen.rgb, max(RADIANCE.a, seen.a * puddle));
		}
	}
#endif
#ifdef BLEND
	ALPHA = alpha;
#endif
#ifdef MASK
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = cutoff;
#endif
}

#include "res://world/light.gdshaderinc"
