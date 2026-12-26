shader_type canvas_item;
// The pictures over the whole view: the blood at the rim, the water before the eyes.
uniform vec4 inner : source_color = vec4(0.0);
uniform vec4 middle : source_color = vec4(0.0);
uniform vec4 outer : source_color = vec4(0.0);
uniform vec2 stops = vec2(0.45, 0.75);
uniform float amount = 1.0;

void fragment() {
	float r = length((UV - 0.5) * 2.0) / 1.41421;
	vec4 c = r < stops.y ? mix(inner, middle, clamp((r - stops.x) / (stops.y - stops.x), 0.0, 1.0)) : mix(middle, outer, clamp((r - stops.y) / (1.0 - stops.y), 0.0, 1.0));
	COLOR = vec4(c.rgb, c.a * amount);
}
