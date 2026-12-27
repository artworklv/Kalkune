shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, ambient_light_disabled, specular_disabled;
// A far tree: one card with the picture of the whole tree from the nearest of 8 directions, lit with a normal map. In a shadow
// map it is there at each distance, turned to the light, without the wind. INSTANCE_CUSTOM = hash, scale, height, kind.
#define TREE
#define LEAF_SHADE 0.25
#include "res://plants/leaf.gdshaderinc"

uniform sampler2D pictures : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D reliefs : filter_linear_mipmap_anisotropic, repeat_disable;      // blue = the light from the sky
uniform float kind_b[16];                 // half the height of the picture
uniform float kind_foot[16];
uniform float kind_tone[16];
uniform float lift = 1.05;
varying vec2 place;                       // in the tile, v down
varying flat vec3 tile;                   // the columns of the 2 views, the row
varying flat float blend;
varying flat float fade;
varying flat vec3 right_g;
varying flat vec3 up_g;
varying flat vec3 eye_g;
varying flat vec3 lamp_g;
varying flat vec3 tone;
varying vec3 seen;                        // the place in the view

void vertex() {
	vec4 fall = COLOR;
	int kind = int(INSTANCE_CUSTOM.w + 0.5);
	float hash = INSTANCE_CUSTOM.x, s = INSTANCE_CUSTOM.y, tall = INSTANCE_CUSTOM.z, h = kind_h[kind] * s * tall;
	mat3 m = mat3(MODEL_MATRIX);
	vec3 foot = MODEL_MATRIX[3].xyz, lean = m[1] / max(m[1].y, 1e-3), mid = foot + bent(lean * 0.5 * h, fall), eye = CAMERA_POSITION_WORLD, to_eye;
	float wide = length(m[0]) / max(s, 1e-3);
	if (IN_SHADOW_PASS) {
		fade = 1.0;
		to_eye = PROJECTION_MATRIX[3][3] > 0.5 ? INV_VIEW_MATRIX[2].xyz : normalize(eye - mid);
	} else {
		float d = distance(mid, eye), along = d * dot(normalize(mid - eye), -INV_VIEW_MATRIX[2].xyz);
		to_eye = (eye - mid) / max(d, 1e-3);
		float room = along * plant_view.x + kind_r[kind] * s * wide;
		if (plant_view.x > 0.0 && along > 0.0 && d * d - along * along < room * room) d /= SCOPE_ZOOM;
		fade = far_part(d);
	}
	soft = lamp_g = tone = right_g = up_g = eye_g = tile = seen = vec3(0.0);
	mist = vec4(0.0);
	place = vec2(0.0);
	back = blend = 0.0;
	if (s <= 0.0 || fade <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		// the card stands in the frame of the tree, then it leans with it
		float full = length(fall.xy);
		vec3 e = turned(to_eye, -full, fall);
		vec2 flat2 = e.xz;
		float len = length(flat2);
		flat2 = len > 1e-3 ? flat2 / len : vec2(0.0, 1.0);
		vec3 right = vec3(flat2.y, 0.0, -flat2.x), up = normalize(vec3(0.0, 1.0, 0.0) - 0.6 * e.y * e);
		vec2 at = vec2(float(VERTEX_ID & 1), float(VERTEX_ID >> 1) * 0.5);
		float b = kind_b[kind] * s;
		vec3 pos = right * (at.x - 0.5) * b * wide + up * (at.y * 2.0 * b - kind_foot[kind] * s) * tall;
		pos.xz += lean.xz * pos.y;
		// the card turns as one piece: with 3 rows of corners a bow would twist its picture
		vec3 pivot = vec3(0.0, 0.5 * fall.z + 0.25 * fall.w, 0.0);
		pos = foot + pivot + turned(pos - pivot, full, fall);
		place = vec2(at.x, 1.0 - at.y);
		// the 2 nearest of the pictures, by the direction to the eye in the frame of the tree
		vec2 spin = normalize(vec2(m[0].x, -m[0].z));
		float a = atan(flat2.x * spin.x - flat2.y * spin.y, flat2.x * spin.y + flat2.y * spin.x) / 6.2831853 * 8.0;
		float v0 = mod(floor(a) + 8.0, 8.0), col = float(kind & 1) * 8.0;
		tile = vec3(col + v0, col + mod(v0 + 1.0, 8.0), float(kind >> 1));
		blend = smoothstep(0.3, 0.7, fract(a));
		if (!IN_SHADOW_PASS) {
			pos.xz += sway(at.y * 2.0 * b * tall, h, hash, fall);
			float trans = kind_trans[kind];
			right_g = turned(right, full, fall);
			up_g = turned(up, full, fall);
			eye_g = normalize(cross(right_g, up_g));
			lamp_g = lamps_on(mid);
			tone = tone_of(trans, hash) * lift * kind_tone[kind];
			back = 0.8 * trans * pow(max(dot(-to_eye, env_sun), 0.0), 3.0);
		}
		vec4 v = VIEW_MATRIX * vec4(pos, 1.0);
		seen = v.xyz;
		if (!IN_SHADOW_PASS) mist = env_fog_at(pos, eye, -v.z);
		VERTEX = IN_SHADOW_PASS ? v.xyz : (VIEW_MATRIX * vec4(pos + 0.55 * kind_r[kind] * s * env_sun, 1.0)).xyz;
		NORMAL = mat3(VIEW_MATRIX) * eye_g;
		POSITION = PROJECTION_MATRIX * v;
	}
}

void fragment() {
	const vec2 SCALE = vec2(0.0625, 0.125);
	vec2 dx = dFdx(place) * SCALE, dy = dFdy(place) * SCALE;
	vec2 uv = (vec2(dither(FRAGCOORD.xy + 37.0) < blend ? tile.y : tile.x, tile.z) + place) * SCALE;
	vec4 c = textureGrad(pictures, uv, dx, dy);
	if (IN_SHADOW_PASS) {
		if (c.a < 0.5) discard;
	} else {
		vec2 texels = (abs(dx) + abs(dy)) * vec2(textureSize(pictures, 0));
		if (c.a * (1.0 + 0.25 * clamp(log2(max(max(texels.x, texels.y), 1e-6)), 0.0, 5.0)) < 0.5 || dither(FRAGCOORD.xy) >= min(fade, 1.0 - veil(seen))) discard;
	}
	vec3 r = textureGrad(reliefs, uv, dx, dy).rgb;
	vec2 q = r.xy * 2.0 - 1.0;
	vec3 n = right_g * q.x + up_g * q.y + eye_g * sqrt(max(0.0, 1.0 - dot(q, q)));
	leaf_sun = (vec3(clamp((dot(n, env_sun) + 0.35) / 1.35, 0.0, 1.0)) + THROUGH * back) * mix(0.6, 1.0, r.b);
	LEAF_OUTPUT(env_linear(c.rgb) * tone, r.b * (leaf_sky(n.y) + lamp_g))
}
