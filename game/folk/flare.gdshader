shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// The light of a signal rocket: it looks at the eye. The picture has sRGB numbers, so the light goes through to_srgb_step: without it
// the wide weak part round the middle was missing.
#include "res://fx/colors.gdshaderinc"
uniform sampler2D spot : source_color, filter_linear, repeat_disable;
uniform float strength = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3])
			* mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec4 light = texture(spot, UV);
	ALBEDO = to_srgb_step(to_linear(light.rgb) * light.a * strength);
	ALPHA = 1.0;
}
