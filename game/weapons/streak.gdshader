// The streaks of the bullets (shots.gd). The colour of a vertex holds 8 bits, a tracer is brighter than 1: so the vertex
// only says which one it is (alpha 0 = tracer, it adds its light).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled;

void fragment() {
	ALBEDO = COLOR.a < 0.5 ? vec3(9.0, 2.2, 0.7) : vec3(1.0, 0.815, 0.392) * 0.6;
	ALPHA = COLOR.a < 0.5 ? 0.0 : 0.6;
}
