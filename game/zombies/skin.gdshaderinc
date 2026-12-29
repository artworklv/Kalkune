// The bones of a zombie in the vertex shader. A row of `bones` = one frame of one clip: 3 texels for each bone, the rows of
// bone × inverse rest. A row of `state` = one body (horde.gd):
//   0  clip A: row, next row, part between them; the weight of clip B
//   1  clip B: row, next row, part; the lost parts (bits)
//   2  the swing of the chest after a hit: axis × angle in the space of the body; the weight of the hit clip
//   3  hit clip: row, next row, part; 1 = a dead body whose parts fly, 2.. = a piece of one: the row of its cuts is SLICES + this
//   4..11 the wounds: place in the rest pose, radius
//   12..44 the move of the 11 parts of a dead body since its death, 3 texels each
// A row of the cuts (ZombieBody.write_cut): 0 = its parts (bits), planes, capsules, 1 = no flesh is shown; 1..4 the planes in the space of
// the body in the pose of its death, the piece is where they point to; 5..8 the same in the world now; 9..20 the way back from the world
// for each plane; from 21 on the capsules that a plane meets, 2 texels each: end, radius; end, 0 limb 1 chest 2 belly 3 head + the bone in it
const int SLICES = 238;           // 240 rows of bodies - 2
uniform highp sampler2D bones : filter_nearest, repeat_disable;
uniform highp sampler2D state : filter_nearest, repeat_disable;
uniform int info[53];             // bits 0..3 = part of the ragdoll, 4 = over spine_01, 5 = over spine_03, 6.. = 1 + the cut that takes it off
uniform int cuts[5];              // the bone of each cut
uniform vec3 joints[7];           // rest places: of the 5 cuts, spine_01, spine_03
uniform int spine;                // the bone spine_01 …
uniform mat4 spine_rest;          // … and its frame in the rest pose

mat4 affine(vec4 a, vec4 b, vec4 c) {
	return mat4(vec4(a.x, b.x, c.x, 0.0), vec4(a.y, b.y, c.y, 0.0), vec4(a.z, b.z, c.z, 0.0), vec4(a.w, b.w, c.w, 1.0));
}

mat4 frame_of(int bone, vec4 at) {
	int row = int(at.x), next = int(at.y), x = 3 * bone;
	vec4 a = mix(texelFetch(bones, ivec2(x, row), 0), texelFetch(bones, ivec2(x, next), 0), at.z);
	vec4 b = mix(texelFetch(bones, ivec2(x + 1, row), 0), texelFetch(bones, ivec2(x + 1, next), 0), at.z);
	vec4 c = mix(texelFetch(bones, ivec2(x + 2, row), 0), texelFetch(bones, ivec2(x + 2, next), 0), at.z);
	return affine(a, b, c);
}

mat4 blend_of(int bone, vec4 a, vec4 b) {
	mat4 m = a.w < 1.0 ? frame_of(bone, a) : mat4(0.0);
	return a.w > 0.0 ? m * (1.0 - a.w) + frame_of(bone, b) * a.w : m;
}

mat4 rigid_inverse(mat4 m) {
	mat3 r = transpose(mat3(m));
	return mat4(vec4(r[0], 0.0), vec4(r[1], 0.0), vec4(r[2], 0.0), vec4(-(r * m[3].xyz), 1.0));
}

mat4 swing_about(vec3 at, vec3 axis, float angle) {
	float c = cos(angle), s = sin(angle), t = 1.0 - c;
	mat3 r = mat3(vec3(t * axis.x * axis.x + c, t * axis.x * axis.y + s * axis.z, t * axis.x * axis.z - s * axis.y),
		vec3(t * axis.x * axis.y - s * axis.z, t * axis.y * axis.y + c, t * axis.y * axis.z + s * axis.x),
		vec3(t * axis.x * axis.z + s * axis.y, t * axis.y * axis.z - s * axis.x, t * axis.z * axis.z + c));
	return mat4(vec4(r[0], 0.0), vec4(r[1], 0.0), vec4(r[2], 0.0), vec4(at - r * at, 1.0));
}

// What is the same for all bones of a body: fetched once for a vertex.
struct Body {
	vec4 a, b, swing, hit;
	int row, lost, cut;
	mat4 low, high, spine_now, spine_back;
};

Body body_of(int row) {
	Body o;
	o.row = row;
	o.a = texelFetch(state, ivec2(0, row), 0);
	o.b = texelFetch(state, ivec2(1, row), 0);
	o.swing = texelFetch(state, ivec2(2, row), 0);
	o.hit = texelFetch(state, ivec2(3, row), 0);
	o.lost = int(o.b.w);
	o.cut = o.hit.w > 1.5 ? SLICES + int(o.hit.w + 0.5) : 0;
	o.low = o.high = mat4(1.0);
	float angle = length(o.swing.xyz);
	if (angle > 0.0001 || o.swing.w > 0.0) {
		mat4 m = blend_of(spine, o.a, o.b);
		o.spine_now = m * spine_rest;
		o.spine_back = rigid_inverse(o.spine_now);
		if (angle > 0.0001) {
			vec3 axis = o.swing.xyz / angle, upper = (m * vec4(joints[6], 1.0)).xyz;
			o.low = swing_about((m * vec4(joints[5], 1.0)).xyz, axis, 0.5 * angle);
			o.high = o.low * swing_about(upper, axis, 0.5 * angle);
		}
	}
	return o;
}

// In the pose of the clips: of a dead body the pose of its death.
mat4 posed_of(Body body, int bone) {
	int bits = info[bone], cut = bits >> 6;
	bool gone = cut > 0 && ((body.lost >> (cut - 1)) & 1) == 1;
	mat4 m = blend_of(bone, body.a, body.b);
	if (gone) {
		// a torn limb is a point at its joint: the skin closes there, the stump covers it
		vec3 at = (blend_of(cuts[cut - 1], body.a, body.b) * vec4(joints[cut - 1], 1.0)).xyz;
		m = mat4(m[0] * 0.001, m[1] * 0.001, m[2] * 0.001, vec4(at, 1.0));
	}
	if ((bits & 16) != 0 && body.swing.w > 0.0) m = m * (1.0 - body.swing.w) + body.spine_now * frame_of(bone, body.hit) * body.spine_back * m * body.swing.w;
	if ((bits & 32) != 0) m = body.high * m;
	else if ((bits & 16) != 0) m = body.low * m;
	return m;
}

// … and where the parts of the ragdoll went since then.
mat4 thrown_of(Body body, int bone, mat4 m) {
	if (body.hit.w > 0.5) {
		int x = 12 + 3 * (info[bone] & 15);
		m = affine(texelFetch(state, ivec2(x, body.row), 0), texelFetch(state, ivec2(x + 1, body.row), 0), texelFetch(state, ivec2(x + 2, body.row), 0)) * m;
	}
	return m;
}

mat4 bone_of(Body body, int bone) {
	return thrown_of(body, bone, posed_of(body, bone));
}
