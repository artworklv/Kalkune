shader_type canvas_item;
render_mode blend_premul_alpha;
// The flare in the hand: a flame that never has the same form twice, sparks, red light round it, and smoke that takes this light.
#include "smoke.gdshaderinc"
uniform vec2 size = vec2(150.0, 124.0);      // px of the picture
uniform vec2 hand = vec2(40.0, 88.0);        // the end of the flare

void fragment() {
	vec2 p = floor(UV * size), d = p - hand;
	float up = -d.y, far = length(d * vec2(1.0, 1.15));
	float burn = 0.72 + 0.4 * noise(vec2(time * 7.0, 1.7)) * noise(vec2(time * 2.3, 9.0)) + 0.12 * noise(vec2(time * 13.0, 4.0));
	// the light: rings in few steps
	float light = burn * exp(-far / 17.0) * (0.92 + 0.16 * pattern(p));
	light = floor(light * 9.0 + pattern(p) * 0.9) / 9.0;
	vec3 color = vec3(0.62, 0.13, 0.075) * light;
	float cover = 0.0;
	// the smoke
	float h = max(up - 3.0, 0.0), k = h / hand.y;
	float middle = 3.0 + 52.0 * pow(k, 0.95) + 16.0 * k * (noise(vec2(h * 0.09 - time * 0.9, 5.0)) - 0.5), wide = (2.2 + 15.0 * k) * (0.7 + 0.7 * noise(vec2(h * 0.17 - time * 1.25, 8.0))), side = (d.x - middle) / wide;
	float n = puffs(vec2(side * 1.2 + 2.0, h * 0.13 - time * 1.25));
	float thick = (1.15 - side * side) * smoothstep(1.0, 0.25, k) * step(1.0, up) * (0.3 + n) - 0.44 + (pattern(p) - 0.5) * 0.34;
	if (thick > 0.0) {
		float lit = burn * exp(-h / 20.0);
		vec3 smoke = mix(vec3(0.27, 0.235, 0.31), vec3(0.86, 0.27, 0.2), floor(clamp(lit, 0.0, 1.0) * 5.0 + 0.5) / 5.0);
		cover = thick > 0.22 ? 0.8 : 0.5;
		color = color * (1.0 - cover) + smoke * cover;
	}
	// the flame leans with the wind, its tip whips
	float tall = 13.0 * burn, t = up / tall;
	float bend = up * 0.55 + 2.2 * t * (noise(vec2(time * 6.0, up * 0.25)) - 0.5) * 2.0;
	float fat = (2.7 * (1.0 - t * 0.85) + 1.3 * (noise(vec2(up * 0.6 - time * 11.0, 3.0)) - 0.4)) * step(-1.0, up) * step(t, 1.0);
	float in_flame = fat > 0.0 ? 1.0 - abs(d.x - bend) / fat : -1.0;
	if (in_flame > 0.0) {
		float heat = in_flame * 0.65 + (1.0 - t) * 0.55;
		color = heat > 0.92 ? vec3(1.0, 0.97, 0.85) : heat > 0.66 ? vec3(1.0, 0.8, 0.42) : heat > 0.4 ? vec3(1.0, 0.45, 0.2) : vec3(0.92, 0.2, 0.16);
		cover = 1.0;
	}
	// sparks fly out and fall
	for (int i = 0; i < 7; i++) {
		float s = float(i), life = time * (0.9 + 0.13 * s) + s * 0.37, age = fract(life), r = hash(vec2(floor(life), s + 1.0)), q = hash(vec2(s + 5.0, floor(life)));
		vec2 at = floor(vec2(2.0 + (r * 34.0 - 9.0) * age, -4.0 - (6.0 + 12.0 * q) * age + 30.0 * age * age) + 0.5);
		if (all(equal(d, at)) && age < 0.55 + 0.4 * r) {
			color = age < 0.4 ? vec3(1.0, 0.86, 0.5) : vec3(0.95, 0.38, 0.2);
			cover = 1.0;
		}
	}
	COLOR = vec4(color, cover);
}
