// The window of a reflex sight: a faint tint and the mark. The mark lies on the bore line at infinity: its place is the
// angle of the view ray in the frame of the gun, so it stays on the target when the eye moves.
#include "res://fx/colors.gdshaderinc"
#include "res://weapons/first_person.gdshaderinc"

uniform int kind = 0;      // 0 Kobra, 1 OKP-7, 2 holographic, 3 mini red dot

varying vec3 ray;

float disc(vec2 p, float r, float w) { return 1.0 - smoothstep(r - w, r + w, length(p)); }
float ring(vec2 p, float r, float t, float w) { return 1.0 - smoothstep(t - w, t + w, abs(length(p) - r)); }
float seg(vec2 p, vec2 a, vec2 b, float t, float w) {
	vec2 pa = p - a, ba = b - a;
	return 1.0 - smoothstep(t - w, t + w, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)));
}

void vertex() {
	ray = VERTEX - (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
#ifdef FIRST_PERSON
	POSITION = first_person((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, PROJECTION_MATRIX);
#endif
}

void fragment() {
	float m = 0.0;
	if (ray.z < 0.0) {
		vec2 a = ray.xy / -ray.z * 1000.0;       // thousandths
		float w = max(length(fwidth(a)) * 0.6, 0.05);
		if (kind == 0) m = max(disc(a, 0.9, w), max(seg(a, vec2(-5.0, -5.5), vec2(0.0, -1.8), 0.6, w), seg(a, vec2(5.0, -5.5), vec2(0.0, -1.8), 0.6, w)));
		else if (kind == 1) m = max(disc(a, 1.0, w), a.y < 1.5 ? ring(a, 7.0, 0.5, w) : 0.0);
		else if (kind == 2) {
			vec2 b = abs(a);
			m = max(max(disc(a, 0.8, w), ring(a, 9.5, 0.55, w)), max(seg(b, vec2(9.5, 0.0), vec2(12.0, 0.0), 0.55, w), seg(b, vec2(0.0, 9.5), vec2(0.0, 12.0), 0.55, w)));
		} else m = disc(a, 1.4, w);
	}
	// the glass: a cold tint, more at its edge
	vec2 e = abs(UV * 2.0 - 1.0);
	float edge = smoothstep(0.8, 1.0, max(e.x, e.y));
	ALBEDO = to_srgb(mix(vec3(0.10, 0.16, 0.20) * (0.3 + edge) * 0.35, vec3(9.0, 0.35, 0.12), m));
	ALPHA = max(0.10 + 0.25 * edge, m);
}
