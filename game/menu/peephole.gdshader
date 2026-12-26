shader_type canvas_item;
// The look behind the peephole: a round picture, its brass ring, the shade of the glass. The square is 300 px, the picture 220.
uniform bool shut = false;

void fragment() {
	vec2 p = (UV - 0.5) * 300.0;
	float r = length(p), aa = fwidth(r);
	vec2 uv = p / 220.0 + 0.5;
	vec3 face = shut ? vec3(0.043, 0.027, 0.02) : mix(vec3(0.102, 0.063, 0.043), texture(TEXTURE, uv).rgb, texture(TEXTURE, uv).a);
	face *= smoothstep(112.0, 66.0, r);
	vec3 ring = r < 123.0 ? vec3(0.663, 0.522, 0.267) : vec3(0.294, 0.204, 0.071);
	vec3 color = mix(face, ring, smoothstep(-aa, aa, r - 110.0));
	float cover = 1.0 - smoothstep(-aa, aa, r - 126.0);
	float shade = 0.6 * (1.0 - smoothstep(126.0, 148.0, length(p - vec2(0.0, 5.0))));
	COLOR = vec4(color * cover, max(cover, shade));
	COLOR.rgb = cover > 0.0 ? COLOR.rgb / max(COLOR.a, 0.001) : vec3(0.0);
}
