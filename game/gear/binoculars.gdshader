shader_type canvas_item;
render_mode unshaded;
// What the binoculars leave of the picture: two round fields that run into each other, their soft edge, the coat of the lenses and the inside
// of the tubes. The world below it is the one picture of the camera, so this pass costs only its own pixels.

uniform vec2 view = vec2(1920.0, 1080.0);      // px of the canvas
uniform float radius = 497.0;                  // px of a field
uniform float side = 388.0;                    // px from the middle of the picture to that of a field
uniform float near = 1.0;                      // 0 = in the hands .. 1 = at the eyes

void over(inout vec4 c, vec3 color, float a) {
	c = vec4(mix(c.rgb, color, a), a + c.a * (1.0 - a));      // rgb has its alpha in it
}

void fragment() {
	vec2 p = UV * view - view / 2.0;
	p.y -= (1.0 - near) * 0.35 * view.y;                      // they come from below …
	float grow = mix(1.5, 1.0, near);                         // … and the eyepieces grow small round the eyes
	p.x = abs(p.x);                                           // the nearer field
	float q = length(p - vec2(side * grow, 0.0)) / (radius * grow);
	vec4 c = vec4(0.0);
	over(c, vec3(0.62, 0.66, 0.38), 0.045);                                                    // the coat lets a little less blue through
	over(c, vec3(0.02, 0.03, 0.03), 0.30 * smoothstep(0.72, 0.96, q));      // the light falls off
	over(c, vec3(0.30, 0.22, 0.48), 0.16 * smoothstep(0.90, 0.945, q) * (1.0 - smoothstep(0.945, 0.98, q)));   // the colour at the edge of a lens
	over(c, vec3(0.008, 0.012, 0.012), smoothstep(0.91, 1.0, q));
	over(c, vec3(0.10, 0.11, 0.10), 0.22 * smoothstep(1.0, 1.015, q) * (1.0 - smoothstep(1.02, 1.09, q)));     // the wall of the tube
	COLOR = vec4(c.rgb / max(c.a, 1e-4), c.a * smoothstep(0.0, 0.35, near));
}
