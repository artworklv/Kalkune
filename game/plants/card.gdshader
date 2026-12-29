shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, ambient_light_disabled, specular_disabled;
// The leaves of a near tree (trees.js of the old game): cards that turn to the eye, each with the picture of a twig. From 10 m
// on the cards become fewer and larger: a card has a rank and shrinks to nothing when the part of the cards falls below it.
// CUSTOM0 size, roll, the part that turns to the eye, shade. CUSTOM1 the axis across, the variant. CUSTOM2 the axis along the
// twig, the rank. The instance: its transform (yaw, scale, lean), COLOR = the fall, INSTANCE_CUSTOM = hash + eighths of char, scale, height, kind.
#define TREE
#define LEAF_SHADE 0.25
#include "res://plants/leaf.gdshaderinc"

const float THIN = 10.0, FULL_TO = 18.0, PART = 0.34, CURVE = 0.7;
// An eye in a crown sees its shaded inside before the bright lawn: near it the leaves have at least this part of the light of the sky.
const float NEAR_LIGHT = 0.75;
const vec2 NEAR_LIT = vec2(2.0, 8.0);    // m
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform int kind = 0;
uniform float hang = 0.0;                 // the twigs of a willow
uniform float lift = 1.2;                 // against the shadows in the corners (SSAO)
varying float shade;
varying flat float fade;
varying vec3 n_game;
varying vec3 tone;
varying vec3 seen;                        // the place in the view: VERTEX is the one in the shadow map

// between the axis of the twig and the axis that faces the eye
vec3 facing(vec3 own, vec3 board, float part) {
	float d = dot(own, board), s = part < 0.5 ? 1.0 : d / max(abs(d), 0.35 * part);
	return normalize(mix(own * s, board, part));
}

void vertex() {
	vec4 fall = COLOR;
	float hash = fract(INSTANCE_CUSTOM.x), burnt = floor(INSTANCE_CUSTOM.x) / 8.0, s = INSTANCE_CUSTOM.y, h = kind_h[kind] * s * INSTANCE_CUSTOM.z;
	mat3 m = mat3(MODEL_MATRIX);
	vec3 foot = MODEL_MATRIX[3].xyz, eye = CAMERA_POSITION_WORLD;
	burnt = clamp(1.7 * burnt - 0.7 * (m * VERTEX).y / h, 0.0, 1.0);      // the fire goes up, and the black follows it
	float d = tree_far(foot + bent(m[1] / max(m[1].y, 1e-3) * 0.5 * h, fall), eye, -INV_VIEW_MATRIX[2].xyz, tree_room(m, kind_r[kind], h));
	fade = far_part(d);
	float k = d < THIN ? 1.0 : mix(1.0, PART, clamp((d - THIN) / (FULL_TO - THIN), 0.0, 1.0));
	float rank = CUSTOM2.w, grow = clamp((1.15 * k - rank) / (0.15 * k), 0.0, 1.0);
	UV = vec2(0.0);
	soft = tone = n_game = seen = vec3(0.0);
	mist = vec4(0.0);
	back = shade = 0.0;
	if (grow <= 0.0 || fade >= 1.0 || fract(rank * 61.0) < burnt * 0.92) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float size = CUSTOM0.x * grow * min(1.6, inversesqrt(k));
		vec3 local = m * VERTEX, centre = foot + bent(local, fall);
		float turn = turn_at(local.y, fall);
		centre.xz += sway(local.y, h, hash, fall);
		vec3 to_eye = normalize(eye - centre);      // the place of the eye, not its direction: a turn of the head moves no leaf
		vec3 rb = vec3(to_eye.z, 0.0, -to_eye.x);
		float flat2 = dot(rb, rb);
		rb = flat2 > 1e-4 ? rb * inversesqrt(flat2) : INV_VIEW_MATRIX[0].xyz;
		vec3 ub = hang > 0.5 ? vec3(0.0, -1.0, 0.0) : cross(to_eye, rb);
		mat3 spin = mat3(normalize(vec3(m[0].x, 0.0, m[0].z)), vec3(0.0, 1.0, 0.0), normalize(vec3(m[2].x, 0.0, m[2].z)));
		float cr = cos(CUSTOM0.y), sr = sin(CUSTOM0.y), phase = 6.283 * fract(rank * 97.0 + hash);
		vec3 right = facing(turned(spin * CUSTOM1.xyz, turn, fall), rb * cr + ub * sr, CUSTOM0.z), up = facing(turned(spin * CUSTOM2.xyz, turn, fall), ub * cr - rb * sr, CUSTOM0.z);
		// the wind: the card rocks in its plane and turns a little about its axis
		float rock = env_wind.z * 0.10 * sin(env_state.x * 1.7 + phase), c2 = cos(rock), s2 = sin(rock);
		vec3 r2 = right * c2 + up * s2;
		up = up * c2 - right * s2;
		right = r2 * (1.0 - env_wind.z * 0.12 * (0.5 + 0.5 * sin(env_state.x * 2.9 + 1.7 * phase)));
		int id = VERTEX_ID & 3;
		vec2 corner = vec2(id == 1 || id == 2 ? 0.5 : -0.5, id > 1 ? 0.5 : -0.5);
		vec3 across = m * (transpose(spin) * (right * corner.x + up * corner.y));      // with the scale and the lean of the tree
		vec3 pos = centre + across * size;
		n_game = normalize(turned(spin * NORMAL, turn, fall) + CURVE * (right * corner.x + up * corner.y));
		UV = vec2((float(kind % 8) + corner.x + 0.5) / 8.0, (float(kind / 8 * 4) + CUSTOM1.w + 0.5 - corner.y) / 8.0);
		float trans = kind_trans[kind];
		shade = mix(max(CUSTOM0.w, NEAR_LIGHT), CUSTOM0.w, smoothstep(NEAR_LIT.x, NEAR_LIT.y, distance(centre, eye)));
		tone = tone_of(trans, hash) * lift * mix(vec3(1.0), vec3(0.10, 0.08, 0.07), min(1.0, burnt * 1.6));
		soft = shade * (leaf_sky(n_game.y) + lamps_on(centre));
		back = 0.8 * trans * pow(max(dot(-to_eye, env_sun), 0.0), 3.0);
		vec4 v = VIEW_MATRIX * vec4(pos, 1.0);
		seen = v.xyz;
		mist = env_fog_at(pos, eye, -v.z);
		VERTEX = (VIEW_MATRIX * vec4(centre + 0.5 * env_sun, 1.0)).xyz;      // the place in the shadow map: not the shadow of its own picture
		NORMAL = mat3(VIEW_MATRIX) * n_game;
		POSITION = PROJECTION_MATRIX * v;
	}
}

void fragment() {
	vec4 c = SMOOTH_TEXELS(leaves, UV);
	vec2 texels = fwidth(UV * vec2(textureSize(leaves, 0)));
	// more alpha for each mip level: a far crown keeps its cover
	if (c.a * (1.0 + 0.25 * clamp(log2(max(max(texels.x, texels.y), 1e-6)), 0.0, 5.0)) < 0.5 || dither(FRAGCOORD.xy) < max(fade, veil(seen))) discard;
	float nl = clamp((dot(normalize(n_game), env_sun) + 0.35) / 1.35, 0.0, 1.0);
	leaf_sun = (vec3(nl) + THROUGH * back) * mix(0.6, 1.0, shade);
	LEAF_OUTPUT(env_linear(c.rgb) * tone, soft)
}
