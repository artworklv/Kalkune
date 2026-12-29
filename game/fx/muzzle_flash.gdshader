shader_type spatial;
render_mode unshaded, skip_vertex_transform, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The burning gas at a muzzle (MuzzleFlash). An instance is a square that faces the camera round the whole flash, and each pixel adds up the
// jets that its line of sight goes through: the flash is right from the side and from behind the gun. Without `fog_disabled` the engine adds
// the colour of the fog to the whole square (#187).
#include "res://fx/colors.gdshaderinc"
#include "res://weapons/first_person.gdshaderinc"

const int PLAIN = 0, SLOTS = 1, BRAKE = 2, CONE = 3, PORTS = 4, TORCH = 5;

varying vec3 at;                   // the pixel in view space
varying flat vec3 mouth;           // the muzzle, the axes of the gun and the length of the flash, in view space
varying flat vec3 right;
varying flat vec3 up;
varying flat vec3 ahead;
varying flat float size;
varying flat int form;
varying flat float reach;          // the length of what burns in this shot, a part of `size`: the square is not larger
varying flat vec4 shot;            // a number of this shot, the part of its life, the strength of the core, of the second flame

float roll(float k) { return fract(sin(shot.x * 91.7 + k * 12.9898) * 43758.5453); }

void vertex() {
	mat3 axes = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	size = length(axes[2]);
	right = axes[0] / size;
	up = axes[1] / size;
	ahead = -axes[2] / size;
	mouth = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	form = int(COLOR.x + 0.5);
	shot = vec4(COLOR.y, COLOR.z, COLOR.w, INSTANCE_CUSTOM.y);
	reach = form == TORCH || shot.w > 0.0 ? 1.0 : form == BRAKE ? 0.9 : 0.7;
	at = mouth + ahead * size * 0.45 * reach + vec3(VERTEX.xy * 2.3 * size * reach, 0.0);
	VERTEX = at;
	NORMAL = vec3(0.0, 0.0, 1.0);
	POSITION = shot.y >= 1.0 ? vec4(0.0, 0.0, -2.0, 1.0) : INSTANCE_CUSTOM.x > 0.5 ? first_person(at, PROJECTION_MATRIX) : PROJECTION_MATRIX * vec4(at, 1.0);
	if (form == TORCH && INSTANCE_CUSTOM.x < 0.5) {      // the ground under a flare that lies does not cut the square: its depth is a little nearer
		vec4 nearer = PROJECTION_MATRIX * vec4(at.xy, min(at.z + 0.6 * size, -0.06), 1.0);
		POSITION.z = nearer.z / nearer.w * POSITION.w;
	}
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float clumps(vec2 p) { return 0.5 * noise(p) + 0.3 * noise(p * 2.3 + 7.1) + 0.2 * noise(p * 5.1 + 3.7); }

// The light of a jet on the line of sight `ray`: from `from` along `way`, `len` long, at most `wide` wide (m).
float jet(vec3 ray, vec3 from, vec3 way, float len, float wide) {
	float c = dot(ray, way), side = max(1.0 - c * c, 0.0001);
	vec3 off = from - ray * dot(ray, from), across = way - ray * c;
	float s = clamp(-dot(off, across) / (side + 0.002), 0.0, len), u = s / len;
	float w = wide * (0.22 + 0.78 * smoothstep(0.0, 0.5, u)) * sqrt(max(0.04, 1.0 - u * u * u));
	w = mix(wide, w, smoothstep(0.0, 0.2, side));            // from behind the widest part shows
	vec3 gap = off + across * s;
	return exp(-1.6 * dot(gap, gap) / (w * w)) * (1.0 - 0.6 * u * u) * min(2.5, 1.0 / sqrt(side + wide * wide / (len * len)));
}

void fragment() {
	vec2 p = (at - mouth).xy / size;
	// most of the square is empty: only the weak glow, without the noise and the jets
	float axis = clamp(dot(p, ahead.xy) / max(dot(ahead.xy, ahead.xy), 0.0001), 0.0, reach);
	vec2 beside = p - ahead.xy * axis;
	bool empty = dot(beside, beside) > (reach < 1.0 ? 0.2 : 0.42);
	float first = shot.z * (1.0 - smoothstep(0.1, 0.9, shot.y)), second = shot.w * (1.0 - smoothstep(0.35, 1.0, shot.y)), heat = 0.0;
	if (!empty) {
		vec2 drift = p * 5.0 - (form == TORCH ? ahead.xy * shot.x * 14.0 : ahead.xy * shot.y * 3.0 - shot.x * vec2(37.0, 91.0));      // a torch: shot.x = its seconds
		vec2 bend = vec2(clumps(drift), clumps(drift + 19.3)) - 0.5;
		vec3 ray = normalize(at + vec3(bend * size * 0.26 * min(1.0, length(p) * 2.0), 0.0));
		float hot = 0.0, ball = 0.0;
		hot += 2.0 * jet(ray, mouth, ahead, 0.1 * size, 0.045 * size);
		if (form == PLAIN) {
			hot += 1.1 * jet(ray, mouth, ahead, (0.2 + 0.2 * roll(1.0)) * size, 0.05 * size);
			ball += 0.8 * jet(ray, mouth + ahead * 0.22 * size, ahead, 0.75 * size, 0.27 * size);
		} else if (form == SLOTS) {
			hot += 1.0 * jet(ray, mouth, ahead, (0.4 + 0.25 * roll(1.0)) * size, 0.055 * size);
			for (int i = 0; i < 5; i++) {
				float a = (float(i) + 0.4 * roll(float(i) + 2.0)) * 1.2566 + shot.x * 6.28;
				vec3 way = normalize(ahead * 0.9 + right * cos(a) + up * sin(a));
				hot += (0.3 + roll(float(i) + 9.0)) * jet(ray, mouth, way, (0.12 + 0.22 * roll(float(i) + 20.0)) * size, 0.036 * size);
			}
			ball += 0.8 * jet(ray, mouth + ahead * 0.2 * size, ahead, 0.75 * size, 0.18 * size);
		} else if (form == BRAKE) {
			hot += 1.2 * jet(ray, mouth, ahead, (0.45 + 0.4 * roll(1.0)) * size, 0.036 * size);
			for (int i = 0; i < 2; i++) {
				vec3 way = normalize(ahead * 0.42 + right * (float(i) * 2.0 - 1.0) + up * (roll(float(i) + 4.0) - 0.5) * 0.3);
				hot += (0.5 + 0.6 * roll(float(i) + 9.0)) * jet(ray, mouth, way, (0.2 + 0.22 * roll(float(i) + 20.0)) * size, 0.06 * size);
			}
			hot += 0.5 * jet(ray, mouth, normalize(up + ahead * 0.3), 0.14 * size, 0.035 * size);
			ball += 0.8 * jet(ray, mouth + ahead * 0.2 * size, ahead, 0.75 * size, 0.17 * size);
		} else if (form == PORTS) {
			hot += 0.8 * jet(ray, mouth, ahead, (0.3 + 0.2 * roll(1.0)) * size, 0.045 * size);
			for (int i = 0; i < 2; i++)
				hot += (0.6 + 0.6 * roll(float(i) + 9.0)) * jet(ray, mouth, normalize(ahead * 0.35 + up + right * (float(i) - 0.5) * 1.3), (0.22 + 0.2 * roll(float(i) + 20.0)) * size, 0.055 * size);
			ball += 0.7 * jet(ray, mouth + ahead * 0.2 * size, ahead, 0.7 * size, 0.16 * size);
		} else if (form == TORCH) {
			hot += 1.5 * jet(ray, mouth, ahead, 0.62 * size, 0.12 * size) + 1.2 * jet(ray, mouth, ahead, 0.3 * size, 0.08 * size);
		} else {
			hot += 1.2 * jet(ray, mouth, ahead, (0.4 + 0.2 * roll(1.0)) * size, 0.09 * size);
			ball += 1.2 * jet(ray, mouth + ahead * 0.05 * size, ahead, 0.95 * size, 0.25 * size);
		}
		float flame = clumps(drift * 1.5 + 41.0);
		heat = hot * first * (0.55 + 0.9 * flame) + min(1.1, ball * second * smoothstep(0.12, 0.85, flame) * 1.7);
	}
	// deep orange where the gas is thin, yellow, white in the core. The last pass takes much of the colour away, so it is purer here than on a photo.
	vec3 light = vec3(1.0, 0.16, 0.0) * heat * 0.5 + vec3(1.0, 0.45, 0.0) * heat * heat * 0.7 + vec3(1.0, 0.8, 0.45) * 0.9 * pow(max(heat - 0.75, 0.0), 2.0);
	light += vec3(1.0, 0.25, 0.0) * 0.012 * (first + second) * exp(-14.0 * dot(p - ahead.xy * 0.2, p - ahead.xy * 0.2));
	if (form == TORCH) {      // strontium: red round a core of white and yellow
		light = vec3(1.0, 0.03, 0.01) * heat * 1.1 + vec3(1.0, 0.5, 0.02) * heat * heat * 0.8 + vec3(1.0, 0.8, 0.45) * 1.6 * pow(max(heat - 0.6, 0.0), 2.0);
		light += vec3(1.0, 0.02, 0.01) * shot.z * 0.1 * exp(-10.0 * dot(p, p));
	}
	vec2 rim = abs(UV - 0.5) * 2.0;           // the light ends inside the square
	float inside = 1.0 - smoothstep(0.75, 0.98, max(rim.x, rim.y));
	ALBEDO = to_srgb_step(min(light, vec3(6.0)) * inside);
	ALPHA = 0.55 * smoothstep(0.05, 0.9, heat) * inside;       // thick fire hides what is behind it: by day it is yellow and not a white veil
}
