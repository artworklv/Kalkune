shader_type canvas_item;
// Layer 2 of the world map: the ground dark and almost without colour, the crowds of players from blue to red.
uniform sampler2D view : hint_screen_texture, filter_nearest, repeat_disable;
uniform vec2 points[128];
uniform int count = 0;
uniform float radius = 100.0;
uniform vec2 area = vec2(1920.0, 1080.0);

float fall(float d) {      // the light of one player from his place to the radius
	if (d < 0.25) return mix(0.14, 0.12, d * 4.0);
	if (d < 0.5) return mix(0.12, 0.066, d * 4.0 - 1.0);
	if (d < 0.75) return mix(0.066, 0.018, d * 4.0 - 2.0);
	return mix(0.018, 0.0, min(1.0, d * 4.0 - 3.0));
}

vec3 heat(float a) {
	const vec4 AT = vec4(0.06, 0.28, 0.5, 0.74);
	vec3 c = mix(vec3(0.149, 0.29, 0.745), vec3(0.086, 0.667, 0.784), clamp((a - AT.x) / (AT.y - AT.x), 0.0, 1.0));
	c = mix(c, vec3(0.275, 0.745, 0.376), clamp((a - AT.y) / (AT.z - AT.y), 0.0, 1.0));
	c = mix(c, vec3(0.965, 0.816, 0.243), clamp((a - AT.z) / (AT.w - AT.z), 0.0, 1.0));
	return mix(c, vec3(0.91, 0.204, 0.102), clamp((a - AT.w) / (1.0 - AT.w), 0.0, 1.0));
}

void fragment() {
	vec3 ground = texture(view, SCREEN_UV).rgb;
	ground = mix(ground, vec3(dot(ground, vec3(0.3, 0.59, 0.11))), 0.72);
	ground = mix(ground, vec3(0.031, 0.063, 0.059), 0.5);
	vec2 p = UV * area;
	float sum = 0.0;
	for (int i = 0; i < count; i++) sum += fall(distance(p, points[i]) / radius);
	// 3 players side by side are at the middle of the scale, 7 at its end
	float a = sqrt(min(1.0, sum));
	COLOR = vec4(mix(ground, heat(a), a < 0.06 ? 0.0 : min(0.85, 1.5 * (a - 0.06))), 1.0);
}
