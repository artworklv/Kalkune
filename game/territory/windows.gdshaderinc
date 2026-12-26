// The windows of the placeholder houses, the far houses and the city: the same schedule on each page. `town_time` = hour, day, night.
// 0 or 1: the window (house, window, storey) is lit now; `seed` = the colour of its light
float window_lit(float house, float window, float storey, out float seed) {
	vec3 p = fract(vec3(house, window + 64.0 * storey, town_time.y) * 0.1031 + vec3(0.1, 0.2, 0.3));
	p += dot(p, p.yzx + 33.33);
	float h = fract((p.x + p.y) * p.z);
	p = fract(vec3(house + 7.0, window + 64.0 * storey, town_time.y) * 0.1031 + vec3(0.1, 0.2, 0.3));
	p += dot(p, p.yzx + 33.33);
	seed = fract((p.x + p.y) * p.z);
	float hour = town_time.x, on = 0.0;
	if (hour > 16.5 + 1.5 * seed && hour < 22.0 + 2.5 * h) on = step(h, 0.62);
	else if (hour >= 22.0 + 2.5 * h || hour < 6.0) on = step(h, 0.07);
	else if (hour >= 6.0 && hour < 7.5 + seed) on = step(h, 0.40);
	return on * town_time.z;
}
vec3 window_glow(float seed) { return mix(vec3(1.0, 0.82, 0.54), vec3(0.87, 0.91, 1.0), step(0.8, seed)); }
