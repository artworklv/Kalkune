shader_type canvas_item;
// The shade over the world map: under the head, under the keys, at the corners.
void fragment() {
	float high = 1.0 / fwidth(UV.y);
	float y = UV.y * high;
	float top = 0.82 * clamp(1.0 - y / 190.0, 0.0, 1.0), low = 0.82 * clamp(1.0 - (high - y) / 150.0, 0.0, 1.0);
	float rim = 0.55 * clamp((length((UV - 0.5) * 2.0) / 1.41421 - 0.58) / 0.42, 0.0, 1.0);
	COLOR = vec4(0.035, 0.059, 0.043, 1.0 - (1.0 - top) * (1.0 - low) * (1.0 - rim));
}
