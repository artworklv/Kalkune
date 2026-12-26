shader_type canvas_item;
// The black round the picture of the sight of the BTR; the radii are parts of the smaller side of the view.
uniform vec2 view = vec2(1920.0, 1080.0);
uniform bool far = false;

void fragment() {
	float r = length((UV - 0.5) * view) / min(view.x, view.y);
	vec3 at = far ? vec3(0.43, 0.45, 0.465) : vec3(0.41, 0.445, 0.47);
	vec4 half_way = far ? vec4(0.04, 0.094, 0.047, 0.5) : vec4(0.0, 0.0, 0.0, 0.55);
	vec4 black = vec4(0.008, 0.012, 0.012, 1.0);
	COLOR = r < at.y ? vec4(half_way.rgb, half_way.a * clamp((r - at.x) / (at.y - at.x), 0.0, 1.0)) : mix(half_way, black, clamp((r - at.y) / (at.z - at.y), 0.0, 1.0));
}
