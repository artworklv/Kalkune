shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// The eye lens of a magnifying sight: the picture of the second camera, the reticle, a little colour fringe and the
// shadow of an eye that is not on the axis at the eye relief.
#include "res://fx/colors.gdshaderinc"
#include "res://weapons/first_person.gdshaderinc"
const float BOOST = 8.0;      // environment.gd BOOST
uniform sampler2D picture : filter_linear, repeat_disable;      // the code of the light x BOOST, without an upper end
uniform sampler2D reticle : source_color, filter_linear_mipmap;
uniform vec3 eye;             // the eye in the axes of the lens, m
uniform float relief = 0.068;
uniform float night = 0.0;    // the gain of the image tube
uniform float clock = 0.0;

// the light (linear) of a point of the picture
vec3 seen_light(vec2 uv) {
	vec3 s = max(textureLod(picture, uv, 0.0).rgb, vec3(0.0));
	return min(mix(s / 12.92, pow((s + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), s)) / BOOST, vec3(1000.0));
}

void vertex() {
	POSITION = first_person((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, PROJECTION_MATRIX);
}

void fragment() {
	vec2 c = UV - 0.5, at = vec2(c.x, -c.y) * 2.0;
	vec3 color = vec3(seen_light(0.5 + c * 1.004).r, seen_light(0.5 + c).g, seen_light(0.5 + c * 0.996).b);
	if (night > 0.0) {
		// the image tube: amplified light on a green phosphor, grain, a darker edge
		float light = dot(color, vec3(0.3, 0.6, 0.1)) * night;
		float n = fract(sin(dot(floor(UV * 420.0), vec2(12.9898, 78.233)) + clock * 61.7) * 43758.5453);
		light = light * (0.8 + 0.4 * n) + 0.012 * n;
		color = vec3(0.16, 1.0, 0.28) * light * (1.0 - 0.45 * dot(at, at));
	}
	// the exit pupil: an eye off the axis or off the eye relief sees a dark crescent
	float off = length(eye.xy), dz = abs(eye.z - relief) / 0.03;
	vec2 way = eye.xy / max(off, 1e-6);
	float seen = 1.0 - smoothstep(0.85 - 0.35 * dz, 1.0 - 0.35 * dz, length(at - way * off / 0.003 * 0.6));
	seen *= 1.0 - smoothstep(0.88, 1.0, length(at));
	vec4 mark = texture(reticle, UV);
	ALBEDO = to_srgb(min(mix(color, to_linear(mark.rgb) * 2.0, mark.a) * seen, vec3(16.0)));
}
