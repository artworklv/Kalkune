shader_type spatial;
render_mode unshaded, cull_disabled, blend_mul, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// What stands on the lawn: no blades there; the height stays.
void fragment() {
	ALBEDO = vec3(1.0, 0.0, 1.0);
	ALPHA = 1.0;
}
