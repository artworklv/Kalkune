// The materials of the vehicles. The body bends (dent.gdshaderinc), its vertices are in the frame of the car. GLASS: all panes of a car,
// UV2.x = the number of the pane. What else differs is a uniform: each shader more costs a Mac time (docs/modules.md, "Rules of the shaders").
// WEATHER_INC and LAMPLIGHT_INC come from the modules `environment` and `lamps`; without them their first versions are there.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#include "res://vehicles/dent.gdshaderinc"
#include "res://world/texels.gdshaderinc"

uniform sampler2D albedo_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D glow_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 albedo = vec3(1.0);          // linear, as all colours here
uniform bool painted = false;             // the coloured texels, the beige paint, get the colour `coat`
uniform vec3 coat = vec3(0.0);
uniform bool has_normal = false;
uniform bool vertex_color = false;
uniform vec3 glow = vec3(0.0);
uniform float rough = 1.0;
uniform float metal = 0.0;
uniform float alpha = 1.0;
uniform float burnt = 0.0;
uniform vec3 burnt_look = vec3(0.12, 0.95, 0.3);      // the part of the colour that stays, the roughness, the most metal
uniform vec4 panes[6];                    // gone, m down, the turn of its door (rad)
uniform vec3 hinges[6];

varying vec3 at_game;
varying vec3 at_normal;

vec3 v_linear(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
vec3 v_srgb(vec3 c) { return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0)); }

void vertex() {
	bend_vertex(VERTEX, NORMAL);
#ifdef GLASS
	int i = int(UV2.x + 0.5);
	vec4 p = panes[i];
	VERTEX.y -= p.y;
	if (p.z != 0.0) {
		float s = sin(p.z), c = cos(p.z);
		vec3 v = VERTEX - hinges[i];
		VERTEX = hinges[i] + vec3(v.x * c + v.z * s, v.y, v.z * c - v.x * s);
		NORMAL = vec3(NORMAL.x * c + NORMAL.z * s, NORMAL.y, NORMAL.z * c - NORMAL.x * s);
	}
	if (p.x > 0.5) VERTEX = vec3(0.0);
#endif
	at_game = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at_normal = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec4 texel = SMOOTH_TEXELS(albedo_map, UV);
	vec3 color = v_linear(texel.rgb) * albedo;
	if (vertex_color) color *= COLOR.rgb;
	if (painted) color = mix(color, coat * min(color.r / 0.36, 1.6), smoothstep(0.4, 0.6, (color.r - color.b) / max(color.r, 1e-3)));
	vec4 orm = SMOOTH_TEXELS(orm_map, UV);
	float roughness = orm.g * rough, metallic = orm.b * metal;
	color *= mix(1.0, burnt_look.x, burnt);
	roughness = mix(roughness, burnt_look.y, burnt);
	metallic = mix(metallic, min(metallic, burnt_look.z), burnt);
	vec3 light = glow * v_linear(texture(glow_map, UV).rgb), face = normalize(at_normal);
#ifdef WEATHER_INC
	vec3 bump = vec3(0.0);
	env_surface(at_game, face, vec4(1.0), false, color, roughness, metallic, bump);
	vec2 relief = SMOOTH_TEXELS(normal_map, UV).rg;
	if (has_normal) NORMAL = env_relief(NORMAL, VERTEX, UV, relief, 1.0);
	if (bump != vec3(0.0)) NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * bump);
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	light += lamp_surface(at_game, FRONT_FACING ? face : -face, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky);
	ENV_OUTPUT(at_game, color, roughness, metallic, sky, light)
#else
	NORMAL_MAP = texture(normal_map, UV).rgb;
	ALBEDO = v_srgb(color);
	EMISSION = v_srgb(light);
	ROUGHNESS = roughness;
	METALLIC = metallic;
#endif
#ifdef GLASS
	ALPHA = alpha;
#endif
}

#ifdef WEATHER_INC
#include "res://world/light.gdshaderinc"
#endif
