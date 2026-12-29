shader_type spatial;
render_mode cull_disabled, specular_occlusion_disabled;
// The curtains (curtains.gd). CUSTOM0 = the panel, the layer of the fabric. An open panel is the same cloth, narrow toward its
// fixed edge, with deeper folds.
#ifndef ROUGH
#define ROUGH 0.9
#endif
#define HOUSE
#include "res://world/holes.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#include "res://world/texels.gdshaderinc"

uniform sampler2DArray fabrics : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// in blocks of 3 rows, 1024 panels wide: place and the open part, the axes (along the wall, into the room), the width and depth when open
uniform highp sampler2D panels : filter_nearest, repeat_disable;
varying vec3 at;
varying vec3 face;
varying flat float layer;

void vertex() {
	int i = int(CUSTOM0.x + 0.5);
	ivec2 p = ivec2(i % 1024, i / 1024 * 3);
	vec4 o = texelFetch(panels, p, 0), axes = texelFetch(panels, p + ivec2(0, 1), 0), open = texelFetch(panels, p + ivec2(0, 2), 0);
	vec2 s = mix(vec2(1.0), open.xy, o.w);
	vec3 along = vec3(axes.x, 0.0, axes.y), into = vec3(axes.z, 0.0, axes.w);
	VERTEX = o.xyz + along * VERTEX.x * s.x + vec3(0.0, VERTEX.y, 0.0) + into * VERTEX.z * s.y;
	NORMAL = normalize(along * NORMAL.x / s.x + vec3(0.0, NORMAL.y, 0.0) + into * NORMAL.z / s.y);
	at = VERTEX;
	face = NORMAL;
	layer = CUSTOM0.y;
}

void fragment() {
	float soot = 1.0, cover = 0.0;
	vec3 f = normalize(face);
	if (dot(mat3(VIEW_MATRIX) * f, VIEW) < 0.0) f = -f;
	if (holed(at, f, vec2(2.0, -500.0), false, soot, cover)) discard;
	vec4 texel = SMOOTH_LAYER(fabrics, UV, layer);
	vec3 color = env_linear(texel.rgb) * soot;
	float sky;
	NORMAL = mat3(VIEW_MATRIX) * f;      // the side of the cloth that the eye sees
	vec3 lamp = lamp_surface(at, f, f, mat3(INV_VIEW_MATRIX) * VIEW, color, ROUGH, 0.0, sky);
	ENV_OUTPUT(at, color, ROUGH, 0.0, sky, lamp)
#ifdef LAMP_THIN
	ALPHA = texel.a;
#endif
}

#include "res://world/light.gdshaderinc"
