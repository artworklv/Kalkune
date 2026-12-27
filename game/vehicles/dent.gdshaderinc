// The dents of a car body in the vertex shader: the function `bend` of dent.gd. A dent is 2 vectors: the contact point and the
// half width; the direction of the push and the impact speed. The vertices are in the frame of the car at rest.
#define DENTS 8
uniform vec4 dent_at[DENTS];
uniform vec4 dent_way[DENTS];
uniform int dent_count = 0;

vec3 bend(vec3 p, int first) {
	for (int i = first; i < dent_count; i++) {
		vec3 d = dent_way[i].xyz;
		float len = length(d.xz);
		if (len < 1e-3) continue;
		vec2 u = d.xz / len;
		bool side = abs(d.x) > abs(d.z);
		float depth = clamp(0.032 * (dent_way[i].w - 4.0), 0.05, side ? 0.32 : 0.70);
		float zone = clamp(2.2 * depth, 0.7, side ? 0.8 : 1.4);
		vec3 e = p - dent_at[i].xyz;
		float s = dot(e.xz, u);
		float across = max(0.0, abs(e.z * u.x - e.x * u.y) - dent_at[i].w);
		float rho = length(vec2(across, 0.6 * max(0.0, abs(e.y) - 0.35)));
		if (s >= zone || rho >= 0.45) continue;
		float m = depth * (1.0 - smoothstep(0.0, 0.45, rho)) * (s <= 0.0 ? 1.0 : 1.0 - smoothstep(0.0, zone, s));
		float a = min(0.02, 0.1 * m), fold = a * sin(19.0 * p.y + 0.6) * sin(23.0 * p.x + 21.0 * p.z);
		p = vec3(p.x + u.x * m + u.y * fold, p.y + a * sin(23.0 * p.x + 1.7) * sin(21.0 * p.z + 2.9), p.z + u.y * m - u.x * fold);
	}
	return p;
}

// The point and its normal after all dents: the bent normal is the cross product of two bent tangents.
void bend_vertex(inout vec3 p, inout vec3 n) {
	if (dent_count == 0) return;
	vec3 t = abs(n.y) < 0.9 ? normalize(vec3(n.z, 0.0, -n.x)) : normalize(vec3(0.0, -n.z, n.y)), s = cross(n, t), q = bend(p, 0);
	if (q != p) {
		vec3 m = cross(bend(p + 0.005 * t, 0) - q, bend(p + 0.005 * s, 0) - q);
		if (dot(m, m) > 1e-16) n = normalize(m);
	}
	p = q;
}
