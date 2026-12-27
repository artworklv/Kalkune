// Made by tools/lamp_rules.mjs from k16_meta.json and kvartal.json. Do not edit.
const float OFF20 = 648.0;
const vec4 STAIRS18[5] = {vec4(82.18, 87.308, 16.882, 19.71), vec4(84.59, 89.521, 33.575, 36.283), vec4(86.99, 92.222, 49.461, 52.308), vec4(89.37, 94.689, 65.429, 68.366), vec4(100.729, 103.491, -0.728, 5.44)};
const vec4 STAIRS14[3] = {vec4(-13.935, -8.195, -59.718, -56.508), vec4(-13.964, -8.195, -43.746, -40.536), vec4(-13.959, -8.195, -27.753, -24.543)};
const vec4 BODY18[7] = {vec4(83.3, 10.184, 91.92, 26.344), vec4(85.71, 26.302, 94.24, 42.905), vec4(88.11, 42.863, 96.59, 58.915), vec4(90.49, 58.882, 99.11, 74.995), vec4(103.771, -1.9, 110.57, 10.68), vec4(100.673, -0.662, 103.575, 10.68), vec4(93.98, 0.291, 100.449, 8.76)};
const vec4 BODY14[4] = {vec4(-11.79, -66.25, -1.099, -17.95), vec4(-13.915, -59.646, -12.39, -57.826), vec4(-13.944, -43.666, -12.39, -41.846), vec4(-13.939, -27.613, -12.39, -25.793)};
const vec3 BODY_LO = vec3(0.3, -2.4, 0.3);
const vec3 BODY_HI = vec3(63.7, 13.7, 9.5);
const vec4 ZONE_A[30] = {vec4(86.14434, -188.29941, 0.64279, 0.76604), vec4(60.36434, -218.81941, 0.64279, 0.76604), vec4(33.23434, -250.74941, 0.64279, 0.76604), vec4(81.04572, -234.95874, 0.76604, -0.64279), vec4(31.59715, -179.71396, -0.64279, -0.76604), vec4(229.54659, -247.17942, 0.64279, 0.76604), vec4(219.69804, -250.54668, 0.64279, 0.76604), vec4(211.02537, -249.9923, 0.64279, 0.76604), vec4(281.14982, -242.96282, 0.64279, 0.76604), vec4(263.00643, -244.98315, 0.64279, 0.76604), vec4(276.02728, -269.68098, 0.64279, 0.76604), vec4(0.31704, -401.60714, 0.96593, 0.25882), vec4(38.0, -354.9, 1.0, 0.0), vec4(149.40449, -230.08846, 0.96479, -0.26303), vec4(74.677, -233.43008, 0.64279, 0.76604), vec4(120.72899, -189.24691, -0.76604, 0.64279), vec4(56.00548, -268.96353, -0.76604, 0.64279), vec4(104.79184, -35.74558, -0.19595, 0.98061), vec4(66.83233, -46.6348, 0.98061, 0.19595), vec4(82.22798, -43.55845, 0.98061, 0.19595), vec4(62.8119, -46.92827, 0.98061, 0.19595), vec4(70.9044, -70.05077, 0.97667, 0.21474), vec4(66.90833, -67.24338, 0.97667, 0.21474), vec4(108.06038, -59.62571, -0.2045, 0.97887), vec4(31.53269, -98.75968, -0.76604, 0.64279), vec4(-39.77071, -35.63873, 0.99974, 0.02269), vec4(163.03899, -104.95773, 0.64812, 0.76154), vec4(172.32817, -65.40409, 0.61841, 0.78586), vec4(133.53045, -144.81112, 0.66783, 0.74431), vec4(134.99684, -118.28945, 0.76492, 0.64412)};
const vec4 ZONE_B[30] = {vec4(16.0, 10.8, 10.0, 0.07), vec4(16.0, 10.8, 10.0, 0.07), vec4(16.0, 10.8, 10.0, 0.07), vec4(22.4, 11.9, 10.0, 0.07), vec4(33.4, 13.7, 10.0, 0.07), vec4(36.38, 18.56, 10.0, 0.07), vec4(8.91, 12.95, 10.0, 0.07), vec4(5.0, 5.0, 10.0, 0.07), vec4(13.79, 55.1, 5.0, 0.14), vec4(6.2, 5.55, 10.0, 0.07), vec4(6.5, 12.9, 10.0, 0.07), vec4(2.9, 4.0, 10.0, 0.07), vec4(31.0, 13.2, 10.0, 0.07), vec4(26.17, 8.34, 10.0, 0.07), vec4(19.5, 8.0, 10.0, 0.07), vec4(19.4, 6.0, 10.0, 0.07), vec4(21.5, 6.1, 10.0, 0.07), vec4(18.1, 7.45, 8.33333, 0.084), vec4(15.7, 7.9, 8.33333, 0.084), vec4(9.95, 7.9, 8.33333, 0.084), vec4(4.0, 7.1, 8.33333, 0.084), vec4(16.3, 14.05, 10.0, 0.07), vec4(3.3, 7.7, 8.33333, 0.084), vec4(9.2, 7.6, 8.33333, 0.084), vec4(33.4, 12.0, 6.66667, 0.105), vec4(7.9, 6.95, 10.0, 0.07), vec4(37.8, 11.0, 6.66667, 0.105), vec4(8.9, 4.0, 10.0, 0.07), vec4(21.5, 13.0, 8.33333, 0.084), vec4(7.6, 5.6, 8.33333, 0.084)};
const vec4 ZONE_C[30] = {vec4(-0.275, 1000.0, 2.925, 0.0), vec4(-1.075, 1000.0, 2.125, 0.0), vec4(-1.175, 1000.0, 2.025, 0.0), vec4(-0.845, 1000.0, 2.455, 0.0), vec4(1000.0, 1000.0, 1.205, 0.0), vec4(-0.145, 1000.0, 7.005, 0.0), vec4(-1.095, 1000.0, 7.005, 0.0), vec4(-1.195, 2.205, 7.005, 0.0), vec4(1000.0, 1000.0, 7.005, 0.0), vec4(1000.0, 1000.0, 7.005, 0.0), vec4(1000.0, 1000.0, 7.005, 0.0), vec4(1000.0, 1000.0, -8.545, 0.0), vec4(1000.0, 1000.0, -4.345, 0.0), vec4(1000.0, 1000.0, -1.095, 0.0), vec4(1000.0, 1000.0, -1.845, 0.0), vec4(1000.0, 1000.0, -1.045, 0.0), vec4(1000.0, 1000.0, -2.625, 0.0), vec4(1000.0, 1000.0, 6.625, 0.0), vec4(1.625, 1000.0, 4.945, 0.0), vec4(1000.0, 1000.0, 4.945, 0.0), vec4(1000.0, 1000.0, 4.945, 0.0), vec4(1000.0, 1000.0, 2.525, 0.0), vec4(1000.0, 1000.0, 2.525, 0.0), vec4(1000.0, 1000.0, 4.125, 0.0), vec4(1.655, 4.455, 7.555, 0.0), vec4(1000.0, 1000.0, 2.535, 0.0), vec4(1.685, 1000.0, 4.825, 0.0), vec4(1000.0, 1000.0, 2.375, 0.0), vec4(1000.0, 1000.0, 1.205, 0.0), vec4(1000.0, 1000.0, 0.805, 0.0)};
const ivec3 ZONE_D[30] = {ivec3(4196, 0, 160), ivec3(4196, 320, 160), ivec3(4196, 640, 160), ivec3(4064, 555, 224), ivec3(3788, 960, 334), ivec3(3788, 69, 364), ivec3(4064, 310, 90), ivec3(4384, 1106, 50), ivec3(3788, 0, 69), ivec3(4384, 1044, 62), ivec3(4064, 490, 65), ivec3(4384, 1320, 29), ivec3(4064, 0, 310), ivec3(4196, 960, 262), ivec3(4196, 1222, 195), ivec3(4384, 816, 194), ivec3(4384, 601, 215), ivec3(4384, 450, 151), ivec3(4384, 0, 131), ivec3(4384, 262, 83), ivec3(4384, 1010, 34), ivec3(3788, 797, 163), ivec3(4384, 345, 28), ivec3(4384, 373, 77), ivec3(4304, 0, 223), ivec3(4304, 1173, 79), ivec3(4304, 669, 252), ivec3(4450, 0, 89), ivec3(4064, 1003, 180), ivec3(4384, 1256, 64)};

vec2 lamp_ids(ivec2 at) {
	vec4 c = floor(texelFetch(lamp_grid, at, 0) * 255.0 + 0.5);
	return vec2(c.r + c.g * 256.0, c.b + c.a * 256.0);
}

// The 2 lamps (row of lamp_data + 1, 0 = none) that shine on the game point p with the normal n. yard = the open air.
vec2 lamp_cell(vec3 p, vec3 n, out bool yard) {
	yard = true;
	p += n * 0.005;      // a door or a ceiling lies exactly on the border of 2 cells: without it each pixel took another room
	if (lamp_places > 0 && p.z < 80.0 && p.z > -483.1) {
		for (int i = 0; i < 30; i++) {
			vec2 d = p.xz + n.xz * ZONE_B[i].w - ZONE_A[i].xy, a = ZONE_A[i].zw;
			vec2 q = vec2(d.x * a.x + d.y * a.y, d.y * a.x - d.x * a.y);
			if (q.x < 0.0 || q.y < 0.0 || q.x >= ZONE_B[i].x || q.y >= ZONE_B[i].y || p.y > ZONE_C[i].z) continue;
			int row = (p.y > ZONE_C[i].x ? 1 : 0) + (p.y > ZONE_C[i].y ? 1 : 0);
			ivec2 c = ivec2(q * ZONE_B[i].z);
			vec2 ids = lamp_ids(ivec2(ZONE_D[i].x + c.y, ZONE_D[i].y + c.x + row * ZONE_D[i].z));
			if (ids.x + ids.y > 0.5) { yard = false; return ids; }
		}
	}
	if (lamp_places == 1) return vec2(0.0);
	vec2 q = p.xz, g = (q - -0.2) * 20.0, ab = vec2(0.0);
	float shift = 0.0, y = p.y;
	bool own = (g.x >= 0.0 && g.x < 1288.0 && g.y >= 0.0 && g.y < 204.0);
	if (!own) {      // house 20: the point in the frame of house 16
		vec3 f = vec3((p.x - 100.6) * 0.75471 - (p.z - 115.5) * 0.65606, p.y - 0.98, (p.x - 100.6) * 0.65606 + (p.z - 115.5) * 0.75471);
		q = f.xz;
		y = f.y;
		g = (q - -0.2) * 20.0;
		own = (g.x >= 0.0 && g.x < 1288.0 && g.y >= 0.0 && g.y < 204.0);
		shift = OFF20;
	}
	if (own) {
		yard = q.y < 0.16 || q.y > 9.64 || q.x < 0.16 || q.x > 63.84;
		if (y < 13.9) {
			float xw = mod(q.x, 16.0);
			bool stair = xw > 6.4 && xw < 9.6 && q.y < 4.9;
			float row = stair ? clamp(floor((y + 0.6) / 2.8) + 1.0, 0.0, 6.0) : (y < -0.11 ? 0.0 : min(6.0, floor((y + 0.11) / 2.8) + 1.0));
			ab = lamp_ids(ivec2(int(g.x), int(g.y) + int(row) * 204));
			ab += shift * step(vec2(0.5), ab);
		}
		return ab;
	}
	vec2 w = p.xz;
	g = (w - vec2(81.6, -2.4)) * 10.0;
	if (g.x >= 0.0 && g.x < 295.0 && g.y >= 0.0 && g.y < 779.0) {      // house 18
		bool stair = false;
		for (int i = 0; i < 5; i++) {
			vec4 r = STAIRS18[i];
			if (p.x > r.x && p.x < r.y && p.z > r.z && p.z < r.w) stair = true;
		}
		int row = (p.y >= (stair ? 0.188 : 0.718) ? 1 : 0) + (p.y >= (stair ? 3.028 : 3.483) ? 1 : 0) + (p.y >= (stair ? 5.788 : 6.293) ? 1 : 0);
		ab = lamp_ids(ivec2(1288 + int(g.y), int(g.x) + row * 295));
		yard = ab.x + ab.y < 0.5;
		if (ab.x > 65534.5 || p.y >= 9.158) ab = vec2(0.0);
		return ab;
	}
	g = (w - vec2(-14.444, -66.75)) * 10.0;
	if (g.x >= 0.0 && g.x < 151.0 && g.y >= 0.0 && g.y < 493.0) {      // house 14
		bool stair = false;
		for (int i = 0; i < 3; i++) {
			vec4 r = STAIRS14[i];
			if (p.x > r.x && p.x < r.y && p.z > r.z && p.z < r.w) stair = true;
		}
		int row = (p.y >= (stair ? -1.808 : -0.943) ? 1 : 0) + (p.y >= (stair ? 1.367 : 1.857) ? 1 : 0) + (p.y >= (stair ? 4.167 : 4.657) ? 1 : 0) + (p.y >= (stair ? 6.967 : 7.457) ? 1 : 0) + (p.y >= (stair ? 9.767 : 10.257) ? 1 : 0);
		ab = lamp_ids(ivec2(2067 + int(g.y), int(g.x) + row * 151));
		yard = ab.x + ab.y < 0.5;
		if (ab.x > 65534.5 || p.y >= 13.047) ab = vec2(0.0);
		return ab;
	}
	vec3 s = p + n * 0.07;      // the garages: their walls are thinner than a cell
	g = (s.xz - vec2(-92.57, -206.125)) * 10.0;
	if (g.x >= 0.0 && g.x < 1151.0 && g.y >= 0.0 && g.y < 1228.0) {
		vec2 c = lamp_ids(ivec2(2560 + int(g.y), int(g.x)));
		if (c.x > 0.5 && s.y < c.y * 0.001 - 10.0) {
			ab.x = c.x;
			yard = false;
		}
	}
	return ab;
}

// The part of the segment from a to b in the box: (t of the entry, t of the exit).
vec2 lamp_span(vec3 a, vec3 b, vec3 lo, vec3 hi) {
	vec3 d = b - a;
	d = mix(d, vec3(1e-4), lessThan(abs(d), vec3(1e-4)));
	vec3 t0 = (lo - a) / d, t1 = (hi - a) / d, tn = min(t0, t1), tf = max(t0, t1);
	return vec2(max(max(tn.x, tn.y), tn.z), min(min(tf.x, tf.y), tf.z));
}
// The body of a house is between the light a and the surface b. A light in a house hides nothing behind that house.
bool lamp_behind(vec3 a, vec3 b) {
	vec2 s = lamp_span(a, b, BODY_LO, BODY_HI);
	if (s.x < s.y && s.x > 0.0 && s.x < 1.0) return true;
	s = lamp_span(vec3((a.x - 100.6) * 0.75471 - (a.z - 115.5) * 0.65606, a.y - 0.98, (a.x - 100.6) * 0.65606 + (a.z - 115.5) * 0.75471), vec3((b.x - 100.6) * 0.75471 - (b.z - 115.5) * 0.65606, b.y - 0.98, (b.x - 100.6) * 0.65606 + (b.z - 115.5) * 0.75471), BODY_LO, BODY_HI);
	if (s.x < s.y && s.x > 0.0 && s.x < 1.0) return true;
	s = lamp_span(a, b, vec3(83.3, -1.662, -1.9), vec3(110.57, 9.118, 74.995));      // house 18
	if (s.x < s.y && s.x < 1.0 && s.y > 0.0) {
		bool into = false;
		for (int i = 0; i < 7; i++) {
			vec4 r = BODY18[i];
			s = lamp_span(a, b, vec3(r.x, -1.662, r.y), vec3(r.z, 9.118, r.w));
			if (s.x >= s.y) continue;
			if (s.x <= 0.0 && s.y > 0.0) {      // the light is in the house
				into = false;
				break;
			}
			if (s.x < 1.0) into = true;
		}
		if (into) return true;
	}
	s = lamp_span(a, b, vec3(-13.944, -3.483, -66.25), vec3(-1.099, 13.807, -17.95));      // house 14
	if (s.x < s.y && s.x < 1.0 && s.y > 0.0) {
		bool into = false;
		for (int i = 0; i < 4; i++) {
			vec4 r = BODY14[i];
			s = lamp_span(a, b, vec3(r.x, -3.483, r.y), vec3(r.z, 13.807, r.w));
			if (s.x >= s.y) continue;
			if (s.x <= 0.0 && s.y > 0.0) {      // the light is in the house
				into = false;
				break;
			}
			if (s.x < 1.0) into = true;
		}
		if (into) return true;
	}
	return false;
}
