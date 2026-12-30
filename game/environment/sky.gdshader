shader_type sky;
// The sky of the old game (autumn.js makeSky): the colours of the hour, the band of the sunset, low clouds that drift
// from the west, stars, the moon, the sun. No TIME: the mirror of the sky would be drawn again in each frame.

global uniform vec3 env_sun_dir;
global uniform vec3 env_moon;
global uniform vec3 env_zenith;
global uniform vec3 env_horizon;
global uniform vec3 env_ground;
global uniform vec4 env_sky;              // cover, night, dusk, the time of the clouds
global uniform vec3 env_bank_eye;         // the eye of the player: POSITION would draw the mirror again with each step
#include "res://world/bank.gdshaderinc"
const float BOOST = 8.0;                  // environment.gd BOOST
uniform float renew = 0.0;                // a new value draws the mirror of the sky again

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float value(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * value(p); p = p * 2.03 + 7.1; a *= 0.5; }
	return s;
}
vec3 encode(vec3 c) { return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0)); }

void sky() {
	vec3 d = EYEDIR;
	float h = d.y, cover = env_sky.x, night = env_sky.y;
	vec3 col = mix(env_horizon, env_zenith, smoothstep(0.0, 0.55, h));
	// the band of the sunset above the place of the sun
	vec2 to_sun = normalize(env_sun_dir.xz + 1e-5);
	col += vec3(1.0, 0.54, 0.235) * env_sky.z * (1.0 - 0.8 * cover) * pow(max(dot(normalize(d.xz + 1e-5), to_sun), 0.0), 3.0) * (1.0 - smoothstep(0.0, 0.35, h));
	if (h < 0.0) col = mix(env_horizon, env_ground, smoothstep(0.0, 0.25, -h));
	else {
		// single clouds in a clear sky, a closed deck in an overcast sky
		vec2 uv = d.xz / (h + 0.12) * 1.6 + vec2(env_sky.w * 0.012, env_sky.w * 0.004);
		float c = fbm(uv), lo = 0.75 - 0.49 * cover;
		float cloud = smoothstep(lo, lo + 0.45, c) * smoothstep(0.0, 0.12, h), clear = 1.0 - cloud;
		vec3 lit = mix(env_horizon * 1.7 + 0.01, vec3(0.96, 0.95, 0.93), 1.0 - night);
		// the noise of the clouds leaves gaps, the deck of a rain cloud has none: no star and no moon in them
		float deck = 1.0 - smoothstep(0.55, 0.85, cover), dark = smoothstep(0.35, 1.0, night);
		if (dark * deck > 0.0 && !AT_CUBEMAP_PASS) {
			vec2 sq = d.xz / (h + 0.4) * 300.0;
			float w = max(fwidth(sq.x), fwidth(sq.y));      // a round dot of a constant size: no flicker when the view turns
			float star = step(0.9985, hash(floor(sq))) * (1.0 - smoothstep(0.15, 0.15 + w, length(fract(sq) - 0.5))) * min(1.0, 1.0 / max(w, 1e-3));
			col += vec3(0.75, 0.8, 0.9) * star * dark * clear * deck;
		}
		float face = smoothstep(0.99968, 0.99972, dot(d, env_moon));
		if (face > 0.0) {      // its seas: a disc without them is a hole in the sky
			vec3 side = normalize(cross(env_moon, vec3(0.0, 1.0, 0.0)));
			vec2 q = vec2(dot(d, side), dot(d, cross(side, env_moon))) * 115.0;
			float seas = smoothstep(0.42, 0.62, 0.65 * value(q + 3.7) + 0.35 * value(q * 2.6 + 9.0));
			col += vec3(0.95, 0.96, 1.0) * mix(1.0, 0.5, seas) * face * night * clear * deck;
		}
		col = mix(col, mix(lit, col * vec3(0.80, 0.82, 0.85), cover), cloud);
		if (cloud > 0.0) col = mix(col, col * 1.12, smoothstep(0.55, 0.9, fbm(uv * 2.7 + 11.0)) * cloud * 0.6);      // the second noise only where a cloud is
		// the sun: a brighter patch through thin cloud, a disc in a clear sky
		float s = max(dot(d, env_sun_dir), 0.0), thin = 1.0 - 0.85 * smoothstep(lo + 0.05, lo + 0.5, c);
		col += vec3(1.0, 0.86, 0.66) * (pow(s, 6.0) * 0.18 + pow(s, 64.0) * 0.35 + pow(s, 900.0) * 1.5 * thin) * thin * (1.0 - night);
	}
	if (AT_CUBEMAP_PASS) col /= BOOST;      // the renderer multiplies the mirror by the exposure too
	else col = mix(col, env_bank_color.rgb, env_bank_at(env_bank_eye + d * 400.0, env_bank_eye));
	COLOR = encode(col + renew * 1e-9);
}
