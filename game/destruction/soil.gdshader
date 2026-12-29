shader_type spatial;
render_mode cull_disabled, specular_occlusion_disabled;
// The earth in a crater and behind the basement walls: its layers by the depth below the old ground, and the broken cover with
// its bed (asphalt, setts, slabs, concrete) at the edge of the pit.
#include "res://world/holes.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#include "res://world/texels.gdshaderinc"

uniform sampler2DArray kinds : filter_nearest, repeat_disable;
uniform sampler2DArray soil_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray soil_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool textured = false;
uniform bool plate = false;      // the earth behind a wall, else the ground of a crater

const float SCALE = 0.62;        // repeats of the picture per metre
const vec3 BOTTOM = vec3(0.3, 1.2, 2.5);

varying vec3 game_at;
varying vec3 game_normal;

void vertex() {
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
}

vec3 flat_color(int l) {
	return l == 0 ? vec3(0.0423, 0.0232, 0.0130) : l == 1 ? vec3(0.1470, 0.0685, 0.0252) : l == 2 ? vec3(0.3515, 0.2541, 0.1329) : vec3(0.1559, 0.0423, 0.0176);
}

// the pictures in the colours of wet Latvian soil: the sand damp and browner
vec3 layer_color(int l, vec3 p, vec3 w) {
	if (!textured) return flat_color(l);
	vec3 c = env_linear(SMOOTH_LAYER(soil_color, p.zy * SCALE, float(l)).rgb) * w.x + env_linear(SMOOTH_LAYER(soil_color, p.xz * SCALE, float(l)).rgb) * w.y
		+ env_linear(SMOOTH_LAYER(soil_color, p.xy * SCALE, float(l)).rgb) * w.z;
	return l == 2 ? c * vec3(0.72, 0.62, 0.48) : c;
}

vec3 layer_normal(int l, vec3 p, vec3 n, vec3 w) {
	if (!textured) return n;
	vec2 x = (texture(soil_normal, vec3(p.zy * SCALE, float(l))).xy * 2.0 - 1.0) * 0.9;
	vec2 y = (texture(soil_normal, vec3(p.xz * SCALE, float(l))).xy * 2.0 - 1.0) * 0.9;
	vec2 z = (texture(soil_normal, vec3(p.xy * SCALE, float(l))).xy * 2.0 - 1.0) * 0.9;
	return normalize(vec3(n.x, x.y + n.y, x.x + n.z) * w.x + vec3(y.x + n.x, n.y, y.y + n.z) * w.y + vec3(z.x + n.x, z.y + n.y, n.z) * w.z);
}

// the kind of the ground at a texel of the crater map
int kind_at(vec2 xz) {
	vec2 t = (xz + vec2(100.0, 92.0)) * 4.0, page = floor(t / 64.0);
	float layer = texelFetch(crater_map, ivec3(ivec2(mod(page, 66.0)), 0), 0).r;
	return int(texelFetch(kinds, ivec3(ivec2(floor(t - page * 64.0)) + 1, int(layer + 0.5)), 0).r * 255.0 + 0.5);
}

// grains on a face with the normal `n`: hole_noise has no change along one line, so the plane of the cut goes with the face
float grain(vec3 p, vec3 n) {
	vec3 a = abs(n);
	return hole_noise(a.z >= a.x && a.z >= a.y ? p : a.x >= a.y ? p.yzx : p.zxy);
}

void fragment() {
	vec3 p = game_at, n = normalize(game_normal);
	vec4 t = crater_at(plate ? p.xz - n.xz * 0.15 : p.xz);
	if (plate) {
		if (p.y > t.a + t.r) discard;
	} else if (!crater_gone(t, p.xz) && t.r > -0.02) discard;
	if (!FRONT_FACING && plate) discard;
	// the depth below the old ground, with wavy borders of the layers
	float depth = t.a - p.y + (hole_noise(p * 1.7) - 0.5) * 0.12 + (hole_noise(vec3(p.x * 0.33, 2.0, p.z * 0.33)) - 0.5) * 0.3;
	int a = depth < BOTTOM.x ? 0 : depth < BOTTOM.y ? 1 : depth < BOTTOM.z ? 2 : 3, b = a;
	float top = a == 0 ? -9.0 : BOTTOM[a - 1], low = a == 3 ? 99.0 : BOTTOM[a], part = 0.0;
	if (depth - top < 0.07 && a > 0) { b = a - 1; part = 0.5 - (depth - top) / 0.14; }
	else if (low - depth < 0.07 && a < 3) { b = a + 1; part = 0.5 - (low - depth) / 0.14; }
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 color = layer_color(a, p, w);
	if (part > 0.0) color = mix(color, layer_color(b, p, w), part);
	// the cover and its bed: asphalt 9 cm, setts 12 cm on sand, slabs, concrete; crushed stone below
	float below = t.a - p.y;
	int kind = plate ? 0 : kind_at(p.xz);
	if (kind > 0) {
		float pebble = grain(p * 31.0, n), grit = grain(p * 61.0, n), wave = below + (grain(p * 4.7, n) - 0.5) * 0.14 + (grain(p * 1.9, n) - 0.5) * 0.12;
		vec3 stones = mix(vec3(0.13, 0.115, 0.095), vec3(0.36, 0.325, 0.275), smoothstep(0.4, 0.8, pebble)) * (0.75 + 0.45 * grit);
		vec3 bed = vec3(0.36, 0.28, 0.18) * (0.8 + 0.35 * grit);
		if (kind == 1) {
			if (below < 0.09) color = vec3(0.05, 0.05, 0.053) * (0.7 + 0.6 * pebble) + vec3(0.07) * smoothstep(0.72, 0.8, grit);
			else if (wave < 0.42) color = stones;
		} else if (kind == 2) {
			if (below < 0.12) {
				// the sides of the setts: blocks of granite of about 10 cm with sand between them
				vec2 across = vec2(p.x + p.z, p.x - p.z) * 5.6, q = abs(fract(across) - 0.5);
				color = max(q.x, q.y) > 0.44 ? bed * 0.7 : mix(vec3(0.17, 0.16, 0.155), vec3(0.3, 0.27, 0.25), hole_noise2(floor(across))) * (0.75 + 0.5 * grit);
			} else if (wave < 0.27) color = bed;
			else if (wave < 0.5) color = stones;
		} else if (kind == 3) {
			if (below < 0.07) color = vec3(0.31, 0.3, 0.28) * (0.75 + 0.5 * grit);
			else if (wave < 0.18) color = bed;
			else if (wave < 0.42) color = stones;
		} else if (kind == 4) {
			if (below < 0.18) color = mix(vec3(0.38, 0.37, 0.35), vec3(0.2, 0.185, 0.17), smoothstep(0.62, 0.72, pebble)) * (0.8 + 0.4 * grit);
			else if (wave < 0.45) color = stones;
		} else if (kind == 5) {
			if (wave < 0.35) color = stones * vec3(1.3, 1.2, 1.05);
		} else if (depth < BOTTOM.z) color = layer_color(2, p, w) * 1.1;
	}
	color *= 0.66;      // wet October soil
	// the old surface round the crater: thrown soil as on the ground round it, the rim darker humus
	if (!plate && (kind == 0 || kind >= 5) && p.y > t.a - 0.08) {
		vec3 skin = kind > 4 ? color * 0.9 : mix(thrown(p, vec3(0.062, 0.044, 0.031)), layer_color(0, p, w) * 0.55, smoothstep(0.0, 0.08, abs(t.r)));
		color = mix(color, skin, smoothstep(t.a - 0.08, t.a - 0.02, p.y));
	}
	float roughness = 0.78, metallic = 0.0, sky;
	vec3 bump = vec3(0.0), relief = layer_normal(a, p, n, w);
	env_surface(p, n, vec4(1.0), false, color, roughness, metallic, bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(relief + bump, 0.0)).xyz);
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(p, n, relief, to_game * VIEW, color, roughness, metallic, sky);
	ENV_OUTPUT(p, color, roughness, metallic, sky, lamp)
}

#include "res://world/light.gdshaderinc"
