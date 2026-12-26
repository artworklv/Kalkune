shader_type canvas_item;
// The round window of the minimap: 216 px in a rect of 228 px, a dark and a light ring.

void fragment() {
	float r = length(UV - 0.5) * 228.0, aa = fwidth(r);
	vec2 uv = (UV - 0.5) * 228.0 / 216.0 + 0.5;
	vec4 c = texture(TEXTURE, uv);
	vec3 ground = mix(vec3(0.078, 0.114, 0.09), c.rgb, c.a);
	vec3 rim = r < 111.0 ? vec3(0.063, 0.102, 0.075) : vec3(0.886, 0.835, 0.706);
	float a = r < 108.0 ? 1.0 : r < 111.0 ? 0.85 : 0.6;
	COLOR = vec4(mix(ground, rim, smoothstep(-aa, aa, r - 108.0)), a * (1.0 - smoothstep(-aa, aa, r - 113.0)));
}
