shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// The map of the lawn seen from above (grass.gd): r = the height, from 10 m over the eye (0) to 54 m under it (1), g = the density of the blades, b = how tall they are.
// `kind` 0 = the ground, 1 = water: no blades where it is above the ground. The vertex colour is the distance to the border of
// two ground materials (red), its blue below red = a garden lot.
uniform float density = 1.0;
uniform int kind = 0;
uniform float base_y = 0.0;
uniform vec4 mown_at[14];                 // the frame of a mown yard: x, z, cos, sin
uniform vec4 mown[14];                    // its rectangle in this frame
varying vec3 p;

void vertex() { p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float d = 1e6, lot = (COLOR.r - COLOR.b) / max(COLOR.r, 0.05);
	for (int i = 0; i < 14; i++) {
		vec2 q = p.xz - mown_at[i].xy;
		q = vec2(q.x * mown_at[i].z - q.y * mown_at[i].w, q.x * mown_at[i].w + q.y * mown_at[i].z);
		d = min(d, length(max(max(mown[i].xy - q, q - mown[i].zw), vec2(0.0))));
	}
	ALBEDO = vec3(clamp((base_y + 10.0 - p.y) / 64.0, 0.0, 1.0), kind == 1 ? 0.0 : density * smoothstep(0.1, 0.5, COLOR.r), smoothstep(14.0, 24.0, d) * (1.0 - 0.8 * clamp(lot, 0.0, 1.0)));
}
