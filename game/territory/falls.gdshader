shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;
// falls.gd: CUSTOM0 = the part (0 sheet, 1 foam, 2 drop, 3 mist), 3 random numbers
#include "res://world/weather.gdshaderinc"
varying flat vec3 own;
varying float fade;
varying vec3 daylight;

void vertex() {
	float part = CUSTOM0.x, life = 0.0, t = mod(TIME, 1000.0);
	vec3 p = VERTEX;
	if (part < 0.5) {      // the sheet shivers more the lower it is
		p.x += UV.y * (0.030 * sin(UV.x * 23.0 + t * 11.0 + UV.y * 7.0) + 0.022 * sin(UV.x * 51.0 - t * 17.0));
		p.y += UV.y * 0.02 * sin(t * 13.0 + UV.x * 31.0);
	}
	vec4 view;
	if (part < 1.5) view = MODELVIEW_MATRIX * vec4(p, 1.0);
	else {
		float size;
		if (part < 2.5) {
			life = fract(t * (1.3 + CUSTOM0.y) + CUSTOM0.w * 7.0);
			float s = life * 0.55;
			p += vec3(0.25 + 1.5 * CUSTOM0.y, 1.0 + 1.6 * CUSTOM0.z, (CUSTOM0.w - 0.5) * 2.2) * s;
			p.y -= 4.9 * s * s;
			size = 0.010 + 0.014 * CUSTOM0.z;
		} else {
			life = fract(t * (0.10 + 0.06 * CUSTOM0.y) + CUSTOM0.w * 5.0);
			p += vec3(0.2 + 0.9 * CUSTOM0.y, 0.35 + 0.8 * CUSTOM0.z, (CUSTOM0.w - 0.5) * 0.9) * life;
			size = 0.30 + 0.75 * life;
		}
		view = MODELVIEW_MATRIX * vec4(p, 1.0);
		view.xy += (UV - 0.5) * 2.0 * size * vec2(1.0, part < 2.5 ? 1.7 : 1.0);
	}
	own = vec3(part, life, CUSTOM0.w);
	fade = 1.0 - smoothstep(65.0, 90.0, -view.z);
#ifdef WEATHER_INC
	daylight = env_ambient(vec3(0.0, 1.0, 0.0), 1.0) * 3.14159 + env_sun_color * 0.3;
#else
	daylight = vec3(1.0);
#endif
	POSITION = PROJECTION_MATRIX * view;
}

float h(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
float n(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float k, t = mod(TIME, 1000.0);
	vec3 c = vec3(0.50, 0.51, 0.48);
	if (own.x < 0.5) {
		// the speed grows on the way down: the streaks get longer
		float d = sqrt(UV.y);
		float s = n(vec2(UV.x * 26.0, d * 3.2 - t * 2.1)) * 0.6 + n(vec2(UV.x * 61.0 + 7.0, d * 6.0 - t * 3.7)) * 0.4;
		float body = n(vec2(UV.x * 7.0 + 3.0, d * 1.3 - t * 0.9)), foam = smoothstep(0.62 - 0.42 * UV.y, 0.92 - 0.34 * UV.y, s);
		float edge = smoothstep(0.0, 0.10, UV.x + 0.09 * (body - 0.5)) * smoothstep(1.0, 0.90, UV.x + 0.09 * (body - 0.5));
		c = mix(vec3(0.17, 0.155, 0.105) * (0.8 + 0.5 * s), c, foam);
		k = mix(0.55, 0.72, foam) * edge * mix(1.0, smoothstep(0.22, 0.52, s * 0.6 + body * 0.5), smoothstep(0.35, 1.0, UV.y));
	} else if (own.x < 1.5) {
		vec2 p = UV * 2.0 - 1.0;      // the foot of the sheet is at the left
		float r = length(p * vec2(0.8, 1.0));
		vec2 w = vec2(p.x * 9.0 - t * 1.6, p.y * 11.0);
		float s = n(w + 1.6 * n(w * 1.7 + t * 0.6)) * 0.62 + n(w * 3.1 - vec2(t * 0.9, 0.0)) * 0.38;
		k = smoothstep(0.22 + 0.42 * r, 0.62 + 0.45 * r, s) * smoothstep(1.0, 0.55, r) * 0.70;
	} else if (own.x < 2.5) {
		k = smoothstep(1.0, 0.3, length(UV * 2.0 - 1.0)) * 0.75 * smoothstep(0.0, 0.08, own.y) * smoothstep(1.0, 0.7, own.y);
	} else {
		k = smoothstep(1.0, 0.0, length(UV * 2.0 - 1.0)) * (0.55 + 0.9 * n(UV * 3.0 + own.z * 40.0 + t * 0.12)) * 0.16 * smoothstep(0.0, 0.25, own.y) * smoothstep(1.0, 0.45, own.y);
	}
	k *= fade;
	if (k < 0.004) discard;
	ALBEDO = max(1.055 * pow(max(c * daylight, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
	ALPHA = k;
}
