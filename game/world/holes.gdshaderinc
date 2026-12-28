// Module `destruction`: what holes and craters take from the world. The twin of web/src/destruction/plans.js, field.js and
// noise.js: the same numbers, or the player meets walls that he does not see.
//   dug(at, up, cover): true = the ground changed here and the low face at `at` is gone; `cover` = thrown soil on the rest.
//   thrown(at, tone): the colour of that soil (`tone`: ground.js TONES of the ground under it).
//   holed(at, normal, cell, fallen, soot, cover): only with #define HOUSE: the holes of one house, and the craters round it.

// Layer 0 finds the page of a place (its layer, its numbers); a page = 64 x 64 texels of 0.25 m and one texel round them:
// surface - base (m), changed (0..1), thrown soil (0..1), base (game y). The last layer has the noise of the edges.
global uniform sampler2DArray crater_map : filter_linear, repeat_disable;
global uniform float crater_on;

// Value noise 0..1 from the lattice of 64 x 64 values in the last layer of the crater map: the twin of `lattice` in
// web/src/destruction/noise.js (noise that is computed here made the browser compile each material for a second).
float hole_noise2(vec2 p) {
	vec2 i = floor(p), f = p - i;
	return textureLod(crater_map, vec3((mod(i, 64.0) + f * f * (3.0 - 2.0 * f) + 1.5) / 66.0, 255.0), 0.0).r;
}

// the same for a point in space: a slanting cut through the plane
float hole_noise(vec3 p) {
	return hole_noise2(p.xy + p.z * vec2(0.71, 0.43));
}

// the edge of a hole goes to and fro
float hole_jag(vec3 p) {
	return 0.34 * (hole_noise(p * 2.1) - 0.5) + 0.14 * (hole_noise(p * 5.3 + 31.0) - 0.5);
}

// the crater map at a game point (x, z)
vec4 crater_at(vec2 xz) {
	vec2 t = (xz + vec2(100.0, 92.0)) * 4.0, page = floor(t / 64.0);
	vec4 found = texelFetch(crater_map, ivec3(ivec2(mod(page, 66.0)), 0), 0);
	if (found.a < 0.5 || found.g != page.x || found.b != page.y) return vec4(0.0, 0.0, 0.0, -1000.0);
	return textureLod(crater_map, vec3((t - page * 64.0 + 1.0) / 66.0, found.r), 0.0);
}

// the old surface is gone here: the edge of a hard cover has bays, teeth, single setts
bool crater_gone(vec4 t, vec2 p) {
	if (t.g < 0.02) return false;
	vec2 c = floor(vec2(0.83 * p.x - 0.56 * p.y, 0.56 * p.x + 0.83 * p.y) * 7.5);
	return t.g + 0.14 * (hole_noise2(c + 5.0) - 0.5) + 0.34 * (hole_noise(vec3(p * 2.1, 4.0)) - 0.5)
		+ 0.26 * (hole_noise(vec3(p * 7.3, 8.0)) - 0.5) > 0.5;
}

bool dug(vec3 at, float up, inout float cover) {
	if (crater_on < 0.5) return false;
	vec4 t = crater_at(at.xz);
	if (at.y >= t.a + up) return false;
	if (crater_gone(t, at.xz)) return true;
	if (t.b > 0.0) {
		float n = 0.6 * hole_noise(vec3(at.xz * 3.1, 7.0)) + 0.4 * hole_noise(vec3(at.xz * 9.7, 3.0));
		cover = smoothstep(0.4, 0.62, t.b * 1.15 + (n - 0.5) * 0.7);
	}
	return false;
}

vec3 thrown(vec3 at, vec3 tone) {
	return tone * (0.7 + 0.35 * hole_noise(vec3(at.xz * 5.3, 1.0)) + 0.3 * hole_noise(vec3(at.xz * 27.0, 6.0)));
}

#ifdef HOUSE
// the rules of the plan (plans.js `rulesOf`)
uniform vec4 hole_rule[64];
uniform float hole_slab = -0.35;      // a floor is cut only this deep in a hole
// the edge of a hole itself is cut only when a later hole takes it: x = how deep a wall is cut, y = the same for a floor (added
// to hole_slab), z = the soot at the edge
uniform vec3 hole_edge = vec3(0.0, 0.0, 0.36);
// a balcony that broke off: the holes that it had then (radius 0 ends the list)
uniform vec4 fall_holes[16];
uniform bool hole_on = false;
// one layer for each height: r = the holes, g = the broken-off balconies (0..1 = -1..1 m)
uniform sampler2DArray hole_field : filter_linear, repeat_disable;

// `r` = [corner, turned axis], [length, depth]: how deep a point is in the turned rectangle
float hole_row(vec2 p, vec4 r, vec2 size) {
	vec2 d = p - r.xy, q = vec2(d.x * r.z + d.y * r.w, d.x * r.w - d.y * r.z), e = min(q, size - q);
	return min(e.x, e.y);
}

float hole_rect(vec2 q, vec4 r, float pad) {
	vec2 e = min(q - r.xy, r.zw - q) + pad;
	return min(e.x, e.y);
}

// inside the outer wall faces, `pad` m wider
bool hole_in(vec2 q, float pad) {
	float d = -1e6;
	bool rows = hole_rule[1].w > 0.5;
	for (int i = 0, n = int(hole_rule[2].x); i < n; i++)
		d = max(d, rows ? hole_row(q, hole_rule[5 + 2 * i], hole_rule[6 + 2 * i].xy) + pad : hole_rect(q, hole_rule[5 + i], pad));
	return d > 0.0;
}

// inside the walls of a stair hall (or below `base` in the turned rows): nothing is cut
bool hole_stair(vec3 p, float base) {
	bool rows = hole_rule[1].w > 0.5;
	int first = 5 + int(hole_rule[2].x) * (rows ? 2 : 1);
	float d = rows ? base + 0.02 - p.y : -1.0;
	for (int i = 0, n = int(hole_rule[2].y); i < n; i++) {
		vec4 a = hole_rule[first + 2 * i], b = hole_rule[first + 2 * i + 1];
		d = max(d, rows ? min(hole_row(p.xz, a, b.xy), b.z - p.y) : min(hole_rect(p.xz, a, 0.0), b.x - p.y));
	}
	return d > 0.0;
}

// horizontal faces that are cut like slabs (only deep in a hole), not like walls
bool hole_keep(vec3 p) {
	if (hole_rule[1].w > 0.5) return false;
	if (p.y < hole_rule[1].y || !hole_in(p.xz, 0.01)) return true;
	int first = 5 + int(hole_rule[2].x) + 2 * int(hole_rule[2].y), keeps = int(hole_rule[2].z);
	float d = -1.0;
	for (int i = 0; i < keeps; i++) d = max(d, min(hole_rect(p.xz, hole_rule[first + 2 * i], 0.0), hole_rule[first + 2 * i + 1].x - p.y));
	for (int i = 0, n = (int(hole_rule[2].w) + 3) / 4; i < n; i++) {
		vec4 e = abs(hole_rule[first + 2 * keeps + i] - p.y);
		d = max(d, 0.03 - min(min(e.x, e.y), min(e.z, e.w)));
	}
	return d > 0.0;
}

// slab-like faces that a deep hole cuts: not the basement floor, not the porches and pads outside
bool hole_floor(vec3 p) {
	return hole_rule[1].w < 0.5 && p.y > (hole_in(p.xz, 0.01) ? hole_rule[1].y : hole_rule[1].z);
}

// distance to the holes and to the broken-off balconies, 1 = far
vec2 hole_distance(vec3 p) {
	vec3 q = (p - hole_rule[3].xyz) / hole_rule[3].w, n = hole_rule[4].xyz;
	if (any(lessThan(q, vec3(0.0))) || any(greaterThan(q, n))) return vec2(1.0);
	float y = clamp(q.y - 0.5, 0.0, n.y - 1.0), low = min(floor(y), n.y - 2.0);
	vec2 uv = q.xz / n.xz;
	return mix(textureLod(hole_field, vec3(uv, low), 0.0).rg, textureLod(hole_field, vec3(uv, low + 1.0), 0.0).rg, y - low) * 2.0 - 1.0;
}

// a game point in the frame of the house
vec3 hole_place(vec3 at) {
	vec2 d = at.xz - hole_rule[0].xy;
	return vec3(d.x * hole_rule[0].z - d.y * hole_rule[0].w, at.y - hole_rule[1].x, d.x * hole_rule[0].w + d.y * hole_rule[0].z);
}

// `fallen`: `at` = the place before the fall, in the frame of the house, and `fall_holes` cut it.
// `cell`: x = 0 never cut, 1 building, 2 decoration and glass (each face); y = the height below which nothing is cut
bool holed(vec3 at, vec3 normal, vec2 cell, bool fallen, inout float soot, inout float cover) {
	vec3 p = at;
	float s = 1.0;
	if (fallen) {
		for (int i = 0; i < 16; i++) {
			if (fall_holes[i].w <= 0.0) break;
			s = min(s, distance(p, fall_holes[i].xyz) - fall_holes[i].w);
		}
		s = max(s, -1.0);
	} else {
		if (crater_on < 0.5 && !hole_on) return false;
		p = hole_place(at);
		if (crater_on > 0.5 && at.y < crater_at(at.xz).a + 0.45 && !hole_in(p.xz, 0.03) && dug(at, 0.45, cover)) return true;
		if (normal.y < 0.5) cover = 0.0;      // thrown soil lies: the side of a curb or a porch keeps its colour
		if (!hole_on) return false;
		vec2 field = hole_distance(p);
		// a broken-off balcony goes up to the facade (4 cm of margin for the filtered edges of its box); the facade stays
		if (cell.x > 0.5 && field.y < 0.04 && !hole_in(p.xz, 0.012)) return true;
		s = field.x;
	}
	if (s >= 0.45) return false;
	s += hole_jag(p);
	if (cell.x > 0.5 && !hole_stair(p, cell.y)) {
		bool wall = cell.x > 1.5 || abs(normal.y) < 0.5 || !hole_keep(p);
		if (wall ? s < hole_edge.x : s < hole_slab + hole_edge.y && hole_floor(p)) return true;
	}
	soot = mix(hole_edge.z, 1.0, smoothstep(0.0, 0.45, s));
	return false;
}
#endif
