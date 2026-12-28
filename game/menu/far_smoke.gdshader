shader_type canvas_item;
// The burning places at the horizon: four columns of smoke that lean with the wind, and the fire below them.
#include "smoke.gdshaderinc"
uniform vec2 size = vec2(310.0, 116.0);      // px of the picture; the fires are at the lowest rows

const vec4 FIRES[4] = { vec4(33.0, 0.72, 0.8, 2.3), vec4(111.0, 0.8, 1.05, 0.0), vec4(172.0, 0.62, 0.9, 5.7), vec4(232.0, 0.5, 0.6, 11.1) };      // x, height, width, seed

void fragment() {
	vec2 p = floor(UV * size);
	float up = size.y - 14.0 - p.y, thick = 0.0, ember = 0.0, fire = 0.0;
	for (int i = 0; i < 4; i++) {
		vec4 f = FIRES[i];
		float h = max(up, 0.0), k = h / size.y;
		float middle = f.x + 46.0 * pow(k, 1.3) + 22.0 * k * (noise(vec2(h * 0.045 - time * 0.3, f.w)) - 0.5);
		float wide = (4.0 + 30.0 * k) * f.z * (0.75 + 0.6 * noise(vec2(h * 0.11 - time * 0.42, f.w + 20.0))), side = (p.x - middle) / wide;
		float n = puffs(vec2(side * 1.3 + f.w, h * 0.085 / f.z - time * 0.42));
		float body = (1.25 - side * side) * smoothstep(1.45 * f.y, 0.55 * f.y, k) * step(0.0, up);
		thick = max(thick, body * (0.35 + n));
		ember = max(ember, body * n * exp(-h / 16.0));
		float flame = (2.0 + 7.0 * f.z) * (0.45 + 0.75 * noise(vec2(p.x * 0.45 + f.w, time * 3.1))) * (1.0 - abs(p.x - f.x) / (13.0 * f.z));
		fire = max(fire, step(up, flame) * step(-4.0, up) * (1.0 - max(up, 0.0) / max(flame, 1.0)));
	}
	float tone = thick - 0.42 + (pattern(p) - 0.5) * 0.2;
	vec3 smoke = tone > 0.5 ? vec3(0.11, 0.115, 0.17) : tone > 0.28 ? vec3(0.165, 0.15, 0.215) : vec3(0.25, 0.19, 0.25);
	smoke = mix(smoke, vec3(0.62, 0.2, 0.17), step(0.3, ember + (pattern(p) - 0.5) * 0.2) * 0.8);
	COLOR = vec4(smoke, step(0.0, tone));
	if (fire > 0.0)
		COLOR = vec4(fire > 0.6 ? vec3(1.0, 0.82, 0.5) : fire > 0.25 ? vec3(1.0, 0.5, 0.26) : vec3(0.88, 0.28, 0.2), 1.0);
}
