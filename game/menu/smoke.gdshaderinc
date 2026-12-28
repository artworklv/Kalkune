// Smoke on the pixel grid of the first page: noise that rises, in steps and with few tones.
uniform float time = 0.0;           // s, in steps: front.gd

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float puffs(vec2 p) {
	return 0.55 * noise(p) + 0.3 * noise(p * 2.1 + 7.3) + 0.15 * noise(p * 4.3 + 3.1);
}

// 0..1, a different value for each pixel of a 4 x 4 field: the pattern between two tones
float pattern(vec2 p) {
	ivec2 i = ivec2(p) & ivec2(3);
	int a = i.x ^ i.y;
	return (float(((a & 1) << 3) | ((i.y & 1) << 2) | (a & 2) | ((i.y & 2) >> 1)) + 0.5) / 16.0;
}
