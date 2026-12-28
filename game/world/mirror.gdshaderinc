// The picture of the frame on water: a march of the reflected ray over the depth of what is drawn before the water (opaque
// things). For a material that draws after them (render_mode depth_draw_always). The option `ssr` and the lake use it.
#ifndef MIRROR_INC
#define MIRROR_INC
uniform highp sampler2D mirror_color : hint_screen_texture, repeat_disable, filter_linear;
uniform highp sampler2D mirror_depth : hint_depth_texture, repeat_disable, filter_nearest;

float mirror_z(vec2 uv, mat4 unproject) {
	float depth = texture(mirror_depth, uv).r;
	if (depth > 0.5) return 1e6;      // the own hands and gun (first_person.gdshaderinc): water does not show them
	vec4 p = unproject * vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
	return p.w == 0.0 ? 1e6 : -p.z / p.w;
}

// `p`, `r` in the view axes; `first` = the first step (m), `grow` = how much longer each next step is, `ends` = the distances over
// which the picture goes out. rgb = linear light, a = its weight.
vec4 mirror(vec3 p, vec3 r, mat4 project, mat4 unproject, float gain, float first, float grow, int steps, vec2 ends) {
	float t = first, st = first, pt = 0.0;
	for (int i = 0; i < steps; i++) {
		vec4 c = project * vec4(p + r * t, 1.0);
		if (c.w <= 0.0) break;
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) break;
		float z = mirror_z(uv, unproject), dz = c.w - z;
		// a crossing within the last step, then some halvings find the surface
		if (z < 3000.0 && dz > 0.0 && dz < 0.3 + (t - pt) * 1.5) {
			float a = pt, b = t;
			for (int k = 0; k < 5; k++) {
				float m = 0.5 * (a + b);
				vec4 cm = project * vec4(p + r * m, 1.0);
				if (cm.w > mirror_z(clamp(cm.xy / cm.w * 0.5 + 0.5, 0.0, 1.0), unproject)) b = m; else a = m;
			}
			vec4 cb = project * vec4(p + r * b, 1.0);
			vec2 ub = cb.xy / cb.w * 0.5 + 0.5, e = min(ub, 1.0 - ub);
			vec3 seen = textureLod(mirror_color, ub, 0.0).rgb;
			seen = mix(seen / 12.92, pow((seen + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), seen)) / gain;
			return vec4(min(seen, vec3(8.0)), smoothstep(0.0, 0.07, min(e.x * 1.5, e.y)) * (1.0 - smoothstep(ends.x, ends.y, b)));
		}
		pt = t;
		st *= grow;
		t += st;
	}
	return vec4(0.0);
}
#endif
