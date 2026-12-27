shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// A flame of the muzzle on the own layer: tile `tile` of fx/particles.png (4 x 4), brighter than white.
#include "res://fx/colors.gdshaderinc"
#include "res://weapons/first_person.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear;
uniform int tile = 8;

void vertex() {
	POSITION = first_person((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, PROJECTION_MATRIX);
}

void fragment() {
	vec4 t = textureLod(atlas, (UV + vec2(float(tile % 4), float(tile / 4))) * 0.25, 0.0);
	ALBEDO = to_srgb_step(to_linear(t.rgb) * 2.0 * t.a);
	ALPHA = 1.0;
}
