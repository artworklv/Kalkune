shader_type spatial;
render_mode skip_vertex_transform, ambient_light_disabled, specular_disabled;
// The trunk and the branches of a near tree. CUSTOM0 = u round the branch, v along it, tint, shade; CUSTOM1 = along the branch.
#define TREE
#define LEAF_SHADE 0.0
#include "res://plants/leaf.gdshaderinc"

uniform sampler2D bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int kind = 0;
uniform vec3 tint = vec3(1.0);
uniform float trunk = 0.2;                // m, the radius
uniform int saw_n = 0;                    // the cuts of chainsaws, the nearest ones (tree_fall.gd)
uniform vec4 saw_tree[8];                 // the foot (x, z), the height of the cut, the radius there
uniform vec4 saw_cut[8];                  // the middle of the trunk there, the direction of the notch, > 0 = sawn through: this many m are gone
varying vec2 gone;                        // in a notch: how deep, how high over its floor, in parts of the radius
varying vec3 n_game;
varying vec3 t_game;
varying vec3 tone;
varying flat float fade;
varying vec4 seen;                        // the place in the view; 1 = a bough: the trunk beside a player stays whole

void vertex() {
	vec4 fall = COLOR;
	float hash = fract(INSTANCE_CUSTOM.x), burnt = floor(INSTANCE_CUSTOM.x) / 8.0, s = INSTANCE_CUSTOM.y, h = kind_h[kind] * s * INSTANCE_CUSTOM.z;
	mat3 m = mat3(MODEL_MATRIX);
	vec3 foot = MODEL_MATRIX[3].xyz, eye = CAMERA_POSITION_WORLD, local = m * VERTEX, pos = foot + bent(local, fall);
	gone = vec2(-1.0);
	for (int i = 0; i < saw_n; i++)
		if (distance(foot.xz, saw_tree[i].xy) < 0.02) {
			vec2 off = local.xz - saw_cut[i].xy;
			gone = vec2(dot(off, vec2(cos(saw_cut[i].z), sin(saw_cut[i].z))) / saw_tree[i].w - 0.3, (local.y - saw_tree[i].z) / saw_tree[i].w);
			if (saw_cut[i].w > 0.0) gone = vec2(0.5, 0.4 * (local.y - saw_tree[i].z) / saw_cut[i].w);
		}
	fade = far_part(tree_far(foot + bent(m[1] / max(m[1].y, 1e-3) * 0.5 * h, fall), eye, -INV_VIEW_MATRIX[2].xyz, tree_room(m, kind_r[kind], h)));
	burnt = clamp(1.7 * burnt - 0.7 * local.y / h, 0.0, 1.0);
	float turn = turn_at(local.y, fall);
	pos.xz += sway(local.y, h, hash, fall);
	n_game = turned(normalize(transpose(inverse(m)) * NORMAL), turn, fall);
	t_game = turned(m * CUSTOM1.xyz, turn, fall);
	UV = vec2((float(kind) * 256.0 + 8.0 + CUSTOM0.x * 240.0) / 4096.0, -CUSTOM0.y);
	tone = mix(vec3(1.0), tint, CUSTOM0.z) * (1.0 - 0.3 * env_state.z) * (1.0 - 0.88 * burnt);
	soft = CUSTOM0.w * (leaf_sky(n_game.y) + lamps_on(pos + 0.1 * n_game));
	back = 0.0;
	vec4 v = VIEW_MATRIX * vec4(pos, 1.0);
	seen = vec4(v.xyz, smoothstep(1.5, 2.5, length(VERTEX.xz) / trunk));
	mist = env_fog_at(pos, eye, -v.z);
	VERTEX = (VIEW_MATRIX * vec4(pos + 0.3 * n_game + 0.3 * env_sun, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * n_game;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	if (gone.x > 0.0 && gone.x < 1.0 && gone.y > 0.0 && gone.y < 0.8 * gone.x) discard;
	if (dither(FRAGCOORD.xy) < max(fade, plant_view.w > 0.0 ? veil(seen.xyz) : seen.w * veil(seen.xyz))) discard;
	vec3 n = normalize(n_game), t = normalize(t_game - n * dot(t_game, n)), m = SMOOTH_TEXELS(bark_n, UV).xyz * 2.0 - 1.0;
	n = normalize(cross(t, n) * m.x + t * m.y + n * sqrt(max(0.0, 1.0 - dot(m.xy, m.xy))));
	leaf_sun = vec3(max(dot(n, env_sun), 0.0));
	LEAF_OUTPUT(env_linear(SMOOTH_TEXELS(bark, UV).rgb) * tone, soft)
}
