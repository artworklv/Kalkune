// The city on the other bank (city.gd): houses, ground, crowns, lights, and the water that mirrors it. The picture of what
// is farther than the camera of the game sees has half the light (HALF), so that a lamp fits into 8 bits.
#include "res://world/weather.gdshaderinc"
#include "res://world/texels.gdshaderinc"

uniform vec3 town_time = vec3(14.5, 0.0, 0.0);
uniform float haze = 9000.0;         // m to 1/e
uniform float exposure = 1.0;        // 0.5 in the picture
varying vec3 at;
varying vec3 up;

#ifdef WEATHER_INC
#define SUN env_sun
#define SUN_COLOR env_sun_color
#define SKY_LIGHT (env_ambient(vec3(0.0, 1.0, 0.0), 1.0) * 3.14159)
#define HORIZON env_horizon
#define ZENITH env_zenith_color()
#define SECONDS env_state.x
#define WIND env_wind.z
vec3 env_zenith_color() { return env_ambient(vec3(0.0, 1.0, 0.0), 1.0); }
#else
#define SUN vec3(0.3, 0.5, -0.8)
#define SUN_COLOR vec3(1.6, 1.5, 1.3)
#define SKY_LIGHT vec3(1.0, 1.1, 1.2)
#define HORIZON vec3(0.45, 0.5, 0.52)
#define ZENITH vec3(0.16, 0.25, 0.36)
#define SECONDS TIME
#define WIND 0.35
vec3 env_srgb(vec3 c) { return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0)); }
vec3 env_linear(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
#endif

float city_hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float city_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(city_hash(i), city_hash(i + vec2(1.0, 0.0)), f.x), mix(city_hash(i + vec2(0.0, 1.0)), city_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec3 city_lit(vec3 albedo, vec3 n, vec3 sun, vec3 sun_color, vec3 sky) {
	return albedo * (sun_color * max(dot(n, sun), 0.0) + sky * (0.62 + 0.38 * n.y)) * 0.318;
}
// What the air leaves of a colour at `p`. The haze is made for a city 3 to 9 km away in clear weather; in drizzle, rain, sleet and fog the
// fog of the world counts too: without it the crowns of the near bank stood dark before trees that the fog had hidden.
float city_clear(vec3 p, vec3 eye) {
	float d = distance(p, eye), clear = exp(-d / haze);
#ifdef WEATHER_INC
	clear *= 1.0 - smoothstep(0.003, 0.006, env_fog.x) * env_fog_at(p, eye, d).a;
#endif
	return clear;
}
// a light goes farther through the haze
vec3 city_haze(vec3 color, vec3 glow, vec3 horizon, float clear, float d) { return mix(horizon, color, clear) + glow * exp(-d / (haze * 1.8)); }
#define OUT(color, glow) ALBEDO = env_srgb(city_haze(color, glow, HORIZON, city_clear(at, CAMERA_POSITION_WORLD), distance(at, CAMERA_POSITION_WORLD)) * exposure);

// the part of a pixel of width w at x that lies in [a, b] of a period of 1
float city_span(float x, float w, float a, float b) {
	float r = clamp((min(b, x + 0.5 * w) - max(a, x - 0.5 * w)) / w, 0.0, 1.0);
	return mix(r, b - a, smoothstep(0.6, 1.4, w));
}

#ifdef LAYER_HOUSE
varying flat vec4 facade;            // length, distance of the windows, height of a storey, storeys
varying flat float number;
#include "res://territory/windows.gdshaderinc"
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
	facade = CUSTOM0;
	number = UV2.x;
}
void fragment() {
	vec3 n = normalize(up), paint = COLOR.rgb, albedo = paint, glow = vec3(0.0);
	float d = distance(at, CAMERA_POSITION_WORLD), night = town_time.z;
	albedo *= 0.86 + 0.28 * city_noise(vec2(dot(at.xz, vec2(0.7, 0.71)) * 0.35, at.y * 0.3)) * (1.0 - smoothstep(900.0, 2500.0, d));
	vec3 flood = paint * COLOR.a * night * vec3(1.0, 0.86, 0.62) * 0.75;      // the floodlight of the churches
	vec3 wall = city_lit(albedo, n, SUN, SUN_COLOR, SKY_LIGHT);
	if (facade.y > 0.1 && facade.w > 0.5) {
		float bays = max(1.0, floor(facade.x / facade.y + 0.5)), wide = facade.x / bays;
		vec2 q = vec2(UV.x / wide, (UV.y - 2.5) / facade.z), w = max(fwidth(q), vec2(1e-4)), c = floor(q), f = fract(q);
		if (c.y >= 0.0 && c.y < facade.w) {
			float half_wide = clamp(0.7 / wide, 0.12, 0.34), top = facade.z > 5.0 ? 0.78 : 0.68;
			float win = city_span(f.x, w.x, 0.5 - half_wide, 0.5 + half_wide) * city_span(f.y, w.y, 0.24, top);
			float frame = city_span(f.x, w.x, 0.45 - half_wide, 0.55 + half_wide) * city_span(f.y, w.y, 0.19, top + 0.04) - win;
			float seed, on = window_lit(number, c.x, c.y, seed);
			vec3 glass = mix(vec3(0.02, 0.026, 0.032), HORIZON * 0.35, 0.35 + 0.3 * city_hash(c + number));
			wall = mix(city_lit(mix(albedo, albedo * 1.25 + 0.05, frame * 0.6), n, SUN, SUN_COLOR, SKY_LIGHT), glass, win);
			glow = window_glow(seed) * vec3(1.0, 0.86, 0.66) * on * win * 1.5;
			flood *= 1.0 - win;
		}
	}
	OUT(wall, glow + flood)
}
#endif

#ifdef LAYER_GROUND
uniform sampler2D map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float water = -26.94;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}
void fragment() {
	if (at.y < water) discard;      // the bed of the river
	vec3 c = env_linear(SMOOTH_TEXELS(map, UV).rgb) * (0.8 + 0.4 * city_noise(at.xz * 0.6)) * 0.6;
	OUT(city_lit(c, normalize(up), SUN, SUN_COLOR, SKY_LIGHT), vec3(1.0, 0.7, 0.4) * 0.004 * town_time.z)
}
#endif

#ifdef LAYER_TREE
// the crowns: one upright card for each tree of the scan, turned to the eye about its axis
varying flat vec3 seed;
varying flat vec2 mid;
void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	float size = MODEL_MATRIX[1].y, a = city_hash(foot.xz), b = city_hash(foot.zx + 3.7), kind = a < 0.2 ? 0.0 : a < 0.86 ? 1.0 : 2.0;      // a spruce, a tree with leaves, a bare one
	vec2 to = normalize(CAMERA_POSITION_WORLD.xz - foot.xz);
	at = foot + vec3(-to.y, 0.0, to.x) * VERTEX.x * size * (kind < 0.5 ? 0.36 : 0.62 + 0.25 * b) + vec3(0.0, (VERTEX.y + 0.5) * size * 1.04, 0.0);
	UV = vec2(VERTEX.x + 0.5, VERTEX.y + 0.5);
	seed = vec3(kind, b, city_hash(foot.xz + 9.1));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float k = city_noise(UV * 7.0 + seed.yz * 40.0), m = city_noise(UV * 17.0 + seed.zy * 60.0), edge;
	if (seed.x < 0.5) edge = (1.0 - UV.y) * 0.95 * (0.7 + 0.3 * fract(UV.y * 7.0)) - abs(p.x) + 0.12 * (m - 0.5);
	else edge = 0.92 - length(vec2(p.x, (p.y - 0.18) * 1.24)) + 0.5 * (k - 0.62) + 0.26 * (m - 0.5);
	float trunk = 0.05 - abs(p.x) - step(0.35, UV.y);
	if (seed.x > 1.5) edge -= 0.26 * smoothstep(0.35, 0.6, m) + 0.05;
	if (max(edge, trunk) < 0.0) discard;
	vec3 leaf = seed.x < 0.5 ? vec3(0.022, 0.036, 0.02) : seed.x > 1.5 ? vec3(0.075, 0.062, 0.048)
		: seed.y < 0.45 ? vec3(0.23, 0.15, 0.035) : seed.y < 0.7 ? vec3(0.13, 0.115, 0.04) : seed.y < 0.88 ? vec3(0.19, 0.075, 0.03) : vec3(0.06, 0.075, 0.03);
	leaf *= (0.55 + 0.6 * UV.y) * (0.7 + 0.6 * k);
	if (edge < trunk) leaf = vec3(0.035, 0.03, 0.025);
	OUT(city_lit(leaf, normalize(vec3(SUN.x * 0.4, 0.75, SUN.z * 0.4)), SUN, SUN_COLOR, SKY_LIGHT), vec3(0.0))
}
#endif

#ifdef LAYER_LAMP
// a light: at least 3 pixels wide, weaker when it is smaller
uniform vec3 color = vec3(1.9, 1.05, 0.42);
uniform float on = 0.0;
varying float strength;
void vertex() {
	at = MODEL_MATRIX[3].xyz;
	vec4 p = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
	float px = 1.7 * abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y / 2.0 / p.w, size = min(max(px, 3.0), 40.0);
	strength = MODEL_MATRIX[1].y * mix(0.55, 1.0, min(1.0, px / size));
	p.xy += VERTEX.xy * 2.0 * size / VIEWPORT_SIZE * p.w;
	if (on <= 0.0) p = vec4(0.0);
	POSITION = p;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = dot(p, p), a = exp(-r * 9.0) * 3.0 + 0.28 * exp(-r * 2.6) * (1.0 - smoothstep(0.7, 1.0, r));
	ALBEDO = env_srgb(color * a * strength * on * exp(-distance(at, CAMERA_POSITION_WORLD) / (haze * 1.8)) * exposure);
	ALPHA = 1.0;
}
#endif

#if defined(LAYER_PICTURE) || defined(LAYER_WATER)
uniform sampler2D picture : filter_linear, repeat_disable;
uniform mat4 picture_view;           // game point -> the picture
uniform float picture_on = 0.0;
vec4 city_seen(vec3 point) {
	vec4 p = picture_view * vec4(point, 1.0);
	vec2 uv = p.xy / p.w * 0.5 + 0.5;
	if (p.w <= 0.0 || any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return vec4(0.0);
	vec4 c = textureLod(picture, vec2(uv.x, 1.0 - uv.y), 0.0);
	return vec4(env_linear(c.rgb) * 2.0, c.a) * picture_on;
}
#endif

#ifdef LAYER_PICTURE
// behind the world, before the sky
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, -0.9999999, 1.0); }
void fragment() {
	vec4 far = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.0, 1.0);
	vec3 way = normalize((INV_VIEW_MATRIX * vec4(far.xyz / far.w, 0.0)).xyz);
	vec4 c = city_seen(CAMERA_POSITION_WORLD + way * 1000.0);
#ifdef WEATHER_INC
	// the sky behind has the fog of an ambush already
	c.rgb = mix(c.rgb, env_bank_color.rgb * c.a, env_bank_at(CAMERA_POSITION_WORLD + way * 400.0, CAMERA_POSITION_WORLD));
#endif
	ALBEDO = env_srgb(c.rgb);
	ALPHA = c.a;
}
#endif

#ifdef LAYER_WATER
// over the water of the tiles, from 45 m on: they have no city in them
float city_wave(vec2 p, float t) { return city_noise(p * 0.55 + t * vec2(0.10, 0.05)) + 0.5 * city_noise(p * 1.6 - t * vec2(0.16, 0.2)) + 0.25 * city_noise(p * 0.09 + t * 0.02); }
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// a little nearer to the eye than it is: it wins over the water of the tiles
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(mix(at, CAMERA_POSITION_WORLD, 0.006), 1.0);
}
void fragment() {
	vec3 v = at - CAMERA_POSITION_WORLD;
	float d = length(v), near = smoothstep(45.0, 130.0, d), t = SECONDS;
	if (near <= 0.0) discard;
	v /= d;
	float calm = 1.0 / (1.0 + d * 0.004);
	vec2 g = vec2(city_wave(at.xz + vec2(0.5, 0.0), t) - city_wave(at.xz - vec2(0.5, 0.0), t), city_wave(at.xz + vec2(0.0, 0.5), t) - city_wave(at.xz - vec2(0.0, 0.5), t)) * (0.02 + 0.05 * WIND) * calm;
	// a wave smears a reflection along the view, that is up and down in the picture
	vec4 m = vec4(0.0);
	float s = (0.006 + 0.02 * WIND) * (0.4 + 0.6 * calm);
	vec3 r = normalize(vec3(v.x, max(-v.y, 0.002), v.z) + vec3(g.x, 0.0, g.y) * 0.25);
	for (int i = 0; i < 7; i++) {
		float k = float(i) - 3.0;
		m += city_seen(at + (r + vec3(0.0, (k + 1.2 * (city_hash(FRAGCOORD.xy + float(i)) - 0.5)) * s, 0.0)) * 700.0) * (1.0 - 0.09 * abs(k));
	}
	m /= 5.92;
	vec3 sky = mix(HORIZON, ZENITH, smoothstep(0.0, 0.55, max(-v.y, 0.0)));
	float f = clamp(0.04 + 0.96 * pow(1.0 - clamp(-v.y, 0.0, 1.0), 5.0), 0.0, 0.88);
	vec3 c = mix(city_lit(vec3(0.035, 0.045, 0.045), vec3(0.0, 1.0, 0.0), SUN, SUN_COLOR, SKY_LIGHT), sky * (1.0 - m.a) + m.rgb, f);
	ALBEDO = env_srgb(mix(HORIZON, c, city_clear(at, CAMERA_POSITION_WORLD)));
	ALPHA = near;
}
#endif
