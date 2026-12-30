shader_type canvas_item;
render_mode blend_disabled, unshaded;
// A part of the drawing of MapGround at its real size: each px is the mean of `fine` x `fine` points of the drawing.
// The middle of a px is a corner of points, so a sample with the linear filter is the mean of 2 x 2 points.
uniform sampler2D drawing : filter_linear, repeat_disable;
uniform int fine = 4;

void fragment() {
	vec2 point = 1.0 / vec2(textureSize(drawing, 0));
	int n = fine / 2;
	vec4 sum = vec4(0.0);
	for (int j = 0; j < n; j++) {
		for (int i = 0; i < n; i++) {
			sum += textureLod(drawing, UV + point * (2.0 * vec2(float(i), float(j)) - float(n - 1)), 0.0);
		}
	}
	COLOR = sum / float(n * n);
}
