shader_type canvas_item;
// The round window of the minimap: 216 px in a rect of 228 px, a dark and a light ring.

void fragment() {
	float r = length(UV - 0.5) * 228.0, aa = fwidth(r);
	vec2 uv = (UV - 0.5) * 228.0 / 216.0 + 0.5;
	vec4 c = texture(TEXTURE, uv);
	// the viewport gives colours that are multiplied by their alpha; the empty ground lets 22 % of the world through
	float cover = c.a + 0.78 * (1.0 - c.a);
	vec3 ground = (c.rgb + vec3(0.078, 0.114, 0.09) * 0.78 * (1.0 - c.a)) / cover;
	vec3 rim = r < 111.0 ? vec3(0.063, 0.102, 0.075) : vec3(0.886, 0.835, 0.706);
	float a = r < 108.0 ? cover : r < 111.0 ? 0.85 : 0.6;
	COLOR = vec4(mix(ground, rim, smoothstep(-aa, aa, r - 108.0)), a * (1.0 - smoothstep(-aa, aa, r - 113.0)));
}
