// Leaves near the eye. The camera of a runner or behind a vehicle goes through crowns: without this a few leaves fill the picture.
global uniform vec4 plant_view;           // the tangent of half the field of a sight at the eye (0 = none), 1 = no near trees, the
                                          // middle of the vehicle that the camera looks at from outside: its height and its distance in the view (0 = none)
const vec2 VEIL_NEAR = vec2(0.3, 1.2);    // m from the eye: gone, whole
const vec2 VEIL_ROUND = vec2(0.2, 0.36);  // tangents round the middle of the vehicle
const float VEIL_MOST = 0.9;              // the part of a crown before the vehicle that goes: the tree still stands there

float dither(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

// 1 = the vehicle of the player is behind this place, `seen` = the place in the view
float veil_before(vec3 seen) {
	if (plant_view.w <= 0.0) return 0.0;
	float off = length(seen.xy / min(seen.z, -0.05) + vec2(0.0, plant_view.z / plant_view.w));
	return (1.0 - smoothstep(VEIL_ROUND.x, VEIL_ROUND.y, off)) * (1.0 - smoothstep(0.7, 0.9, -seen.z / plant_view.w));
}
// the part of the leaves that goes there, for the dither; not for a shadow map
float veil(vec3 seen) {
	return max(1.0 - smoothstep(VEIL_NEAR.x, VEIL_NEAR.y, length(seen)), VEIL_MOST * veil_before(seen));
}
