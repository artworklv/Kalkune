shader_type canvas_item;
// The picture after the own death: without colour, with more contrast.
uniform sampler2D view : hint_screen_texture, filter_nearest, repeat_disable;
uniform float gray = 0.0;

void fragment() {
	vec3 c = texture(view, SCREEN_UV).rgb;
	c = mix(c, vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), gray);
	COLOR = vec4((c - 0.5) * (1.0 + 0.15 * gray) + 0.5, 1.0);
}
