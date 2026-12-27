// The own look of two grounds, for a shader with #define WX_PAVING (OLD_TAR and LOOSE of autumn.js). `px` = m of ground in half
// a pixel: what is smaller than a pixel fades. weather.gdshaderinc includes this file and calls the functions.

vec2 env_hash22(vec2 p) { return vec2(env_hash2(p + 3.7), env_hash2(p.yx + 91.3)); }

// the distance to the nearest border of the Voronoi cells of size 1
float env_cells(vec2 x) {
	vec2 n = floor(x), f = x - n, mg = vec2(0.0), mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j)), r = g + env_hash22(n + g) - f;
		float d = dot(r, r);
		if (d < md) {
			md = d;
			mr = r;
			mg = g;
		}
	}
	md = 8.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = mg + vec2(float(i), float(j)), r = g + env_hash22(n + g) - f, d = r - mr;
		if (dot(d, d) > 0.0001) md = min(md, dot(0.5 * (mr + r), normalize(d)));
	}
	return md;
}

// Old asphalt. To a wear of 0.5 it is of one piece with cracks only, above it the asphalt of many repairs: patches over
// patches in other greys, nets of cracks, seams closed with tar. Nothing repeats.
void env_old_tar(vec2 at, float wear, float px, inout vec3 color) {
	if (wear <= 0.03) return;
	vec2 p = mod(at, 1024.0), q = mod(p, 89.0);      // far from the origin the fine grain lay in stripes
	float whole = 1.0, wob = env_value(p * 3.1), fine = env_value(q * 9.0), crumb = env_value(q * 27.0), many = smoothstep(0.45, 0.95, wear);
	// two sizes of patches, the small ones over the large ones; some holes are only filled with gravel
	for (int l = 0; l < 2 && many > 0.0; l++) {
		float size = l == 0 ? 5.2 : 2.1, other = float(l) * 300.0;
		vec2 cell = floor(p / size) + other;
		for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
			vec2 c = cell + vec2(float(i), float(j));
			if (env_hash2(c + 17.0) > (l == 0 ? 0.62 : 0.55) * many) continue;
			vec2 h = env_hash22(c), s = env_hash22(c + 41.0), d = p - (c - other + 0.15 + 0.7 * h) * size;
			float a = 6.2832 * env_hash2(c + 29.0), t = env_hash2(c + 53.0), ca = cos(a), sa = sin(a);
			vec2 reach = l == 0 ? mix(vec2(1.1, 0.7), vec2(2.9, 1.5), s) : mix(vec2(0.16, 0.13), vec2(0.95, 0.60), s * s);
			vec2 e = vec2(ca * d.x + sa * d.y, ca * d.y - sa * d.x) / reach;
			e *= e;
			// m outside the edge, which is torn
			float r = (pow(dot(e, e), 0.25) - 1.0) * min(reach.x, reach.y) + 0.22 * (wob - 0.5) + 0.10 * (fine - 0.5) + 0.03 * (crumb - 0.5), soft = 0.012 + px;
			float inside = 1.0 - smoothstep(-soft, soft, r);
			if (l == 1 && t > 0.72) {
				color = mix(color, vec3(0.250, 0.182, 0.118) * (0.62 + 0.75 * crumb), inside * (0.55 + 0.4 * fine));
				color *= 1.0 - 0.35 * (1.0 - smoothstep(0.0, 0.05 + px, abs(r + 0.02)));      // the shade of the rim
			} else {
				color *= mix(1.0, t < 0.45 ? 0.66 + 0.40 * t : 1.04 + 0.30 * (t - 0.45), inside);
				color *= 1.0 - 0.28 * (0.4 + fine) * (1.0 - smoothstep(0.0, 0.012 + px, abs(r))) * min(1.0, 0.014 / px);      // its seam
			}
			whole = mix(whole, t < 0.45 ? 0.25 : 0.8, inside);
		}
	}
	vec2 bend = vec2(wob, env_value(p.yx * 3.1 + 5.0));
	float net = smoothstep(0.0, 0.16, 0.55 * env_value(p * 0.47 + 71.0) + 0.45 * env_value(p * 1.6 + 13.0) - (0.98 - 0.46 * wear)) * whole;
	if (net > 0.01) {
		vec2 bent = (p + 0.07 * bend + 0.05 * vec2(fine, env_value(p.yx * 9.0 + 9.0))) * 8.5;
		float w = 0.0015 + 0.0045 * crumb, line = min(1.0, (w + 0.003) / px) * smoothstep(0.15, 0.6, fine + 0.6 * net - 0.2);
		if (line > 0.0) line *= 1.0 - smoothstep(w, w + 0.004 + px, env_cells(bent) / 8.5);
		color *= 1.0 - net * (0.10 + 0.52 * line);
		color *= 1.0 + 0.14 * net * (env_hash2(floor(bent)) - 0.5);
	}
	// long cracks, and cracks closed with tar, dull by now
	float w = 0.002 + 0.008 * wob * wob;
	float crack = smoothstep(0.0, 0.10, env_value(p * 0.31 + 23.0) - (0.88 - 0.52 * wear)) * whole * smoothstep(0.1, 0.45, env_value(p * 1.9 + 7.0)) * min(1.0, (w + 0.004) / px);
	float sealed = many * smoothstep(0.70, 0.76, env_value(p * 0.17 + 59.0)) * min(1.0, 0.04 / px);
	if (crack + sealed > 0.0) {
		vec2 wide = p + 0.75 * vec2(env_value(p * 0.9 + 3.0), env_value(p.yx * 0.9 + 37.0)) + 0.16 * bend + 0.07 * vec2(fine, crumb);
		float e = env_cells(wide * 0.33) / 0.33;
		color *= 1.0 - 0.62 * (1.0 - smoothstep(w, w + 0.005 + px, e)) * crack;
		color = mix(color, vec3(0.055, 0.052, 0.048), 0.7 * sealed * (1.0 - smoothstep(0.022, 0.034 + px, e + 0.02 * (fine - 0.5))));
	}
	// the binder is gone: light stones stand out
	float bare = many * smoothstep(0.52, 0.72, env_value(p * 0.8 + 47.0)) * whole;
	if (bare > 0.0) color *= 1.0 + bare * (0.10 + 0.55 * (env_value(q * 43.0) - 0.45));
}

// Gravel and earth: heaps of small stones, pale dry and dark damp patches, single pale stones that one sees from afar.
void env_loose(vec2 at, float stones, float px, inout vec3 color) {
	vec2 q = mod(at, 89.0);
	float heap = 0.6 * env_value(at * 0.9 + 5.0) + 0.4 * env_value(at * 3.3 + 19.0);
	color *= 0.80 + 0.42 * heap;
	color *= mix(vec3(1.0), vec3(0.66, 0.60, 0.54), smoothstep(0.60, 0.74, 0.7 * env_value(at * 0.55 + 83.0) + 0.3 * env_value(at * 2.7)));
	for (int l = 0; l < 2; l++) {
		float size = l == 0 ? 0.048 : 0.125;
		vec2 c = floor(q / size), f = q / size - c;
		if (env_hash2(c + 23.0) < 1.0 - stones * (l == 0 ? 0.62 : 0.16) * smoothstep(0.25, 0.65, heap)) continue;
		vec2 d = f - vec2(env_hash2(c + 2.0), env_hash2(c.yx + 57.0)) * 0.5 - 0.25;
		float a = 6.2832 * env_hash2(c + 11.0), ca = cos(a), sa = sin(a), far = px / size, wide = 0.14 + 0.20 * env_hash2(c + 71.0);
		vec2 e = abs(vec2(ca * d.x + sa * d.y, ca * d.y - sa * d.x) * vec2(0.85, 1.35));
		float r = 0.6 * length(e) + 0.5 * max(e.x, e.y) + 0.10 * (env_value(q / size * 3.0) - 0.5);      // broken stone, not coins
		color *= 1.0 - 0.35 * (1.0 - smoothstep(wide, wide + 0.18, r)) * min(1.0, 0.3 / max(far, 0.001));      // its shade
		float seen = (1.0 - smoothstep(wide - far * 0.5, wide + far, r)) * min(1.0, 1.3 * wide / max(far, 0.001));
		color = mix(color, mix(vec3(0.50, 0.40, 0.30), vec3(0.24, 0.19, 0.15), env_hash2(c + 37.0)), 0.85 * seen);
	}
}
