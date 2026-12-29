shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The last pass (FinalShader of autumn.js): the 3D picture of the view (sRGB code of the light x BOOST) with FXAA or the blur
// outside the sights, the colours of October, vignette, grain, AgX as in three.js, a dither against bands.

const float BOOST = 8.0;                  // environment.gd BOOST
uniform sampler2D view : filter_linear, repeat_disable;
uniform float seconds = 0.0;
uniform float exposure = 1.15;
uniform float aim = 0.0;                  // 0..1: down the sights
uniform vec2 sharp = vec2(0.1, 0.4);      // the radius where the blur begins and where it is full
uniform bool fxaa = false;

// exact inverse of the code of the renderer, also far above 1. A pixel that is no number is black: its exponent has all bits. Not isnan():
// Chrome on a Mac then turns off the fast mathematics of the whole program (tools/fastMath.mjs).
vec3 read(vec2 uv) {
	vec3 s = textureLod(view, uv, 0.0).rgb;
	if (any(equal(floatBitsToUint(s) & uvec3(0x7F800000u), uvec3(0x7F800000u)))) return vec3(0.0);
	return min(pow((max(s, vec3(0.0)) + 0.055) / 1.055, vec3(2.4)) * step(vec3(1e-6), s) / BOOST, vec3(1000.0));
}
float luma(vec3 c) { float l = dot(c, vec3(0.2126, 0.7152, 0.0722)); return sqrt(l / (1.0 + l)); }
float noise(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

vec3 smooth_edges(vec2 uv, vec2 px) {
	vec3 m = read(uv);
	float lm = luma(m), nw = luma(read(uv - px)), se = luma(read(uv + px)), ne = luma(read(uv + vec2(px.x, -px.y))), sw = luma(read(uv + vec2(-px.x, px.y)));
	float lo = min(lm, min(min(nw, ne), min(sw, se))), hi = max(lm, max(max(nw, ne), max(sw, se)));
	if (hi - lo < max(0.03, hi * 0.1)) return m;
	vec2 dir = vec2(-((nw + ne) - (sw + se)), (nw + sw) - (ne + se));
	float least = 1.0 / (min(abs(dir.x), abs(dir.y)) + max((nw + ne + sw + se) * 0.03125, 0.0078125));
	dir = clamp(dir * least, vec2(-8.0), vec2(8.0)) * px;
	vec3 a = 0.5 * (read(uv - dir * 0.16667) + read(uv + dir * 0.16667));
	vec3 b = a * 0.5 + 0.25 * (read(uv - dir * 0.5) + read(uv + dir * 0.5));
	float lb = luma(b);
	return lb < lo || lb > hi ? a : b;
}

vec3 agx_curve(vec3 x) {
	vec3 x2 = x * x, x4 = x2 * x2;
	return 15.5 * x4 * x2 - 40.14 * x4 * x + 31.96 * x4 - 6.868 * x2 * x + 0.4298 * x2 + 0.1191 * x - 0.00232;
}
vec3 agx(vec3 c) {
	const mat3 to2020 = mat3(vec3(0.6274, 0.0691, 0.0164), vec3(0.3293, 0.9195, 0.0880), vec3(0.0433, 0.0113, 0.8956));
	const mat3 from2020 = mat3(vec3(1.6605, -0.1246, -0.0182), vec3(-0.5876, 1.1329, -0.1006), vec3(-0.0728, -0.0083, 1.1187));
	const mat3 inset = mat3(vec3(0.856627153315983, 0.137318972929847, 0.11189821299995), vec3(0.0951212405381588, 0.761241990602591, 0.0767994186031903), vec3(0.0482516061458583, 0.101439036467562, 0.811302368396859));
	const mat3 outset = mat3(vec3(1.1271005818144368, -0.1413297634984383, -0.14132976349843826), vec3(-0.11060664309660323, 1.157823702216272, -0.11060664309660294), vec3(-0.016493938717834573, -0.016493938717834257, 1.2519364065950405));
	c = inset * (to2020 * c);
	c = clamp((log2(max(c, vec3(1e-10))) + 12.47393) / (4.026069 + 12.47393), vec3(0.0), vec3(1.0));
	c = outset * agx_curve(c);
	return clamp(from2020 * pow(max(c, vec3(0.0)), vec3(2.2)), vec3(0.0), vec3(1.0));
}

// AgX makes each bright red or orange pale. Light of nearly one pure colour (a flame, a red flare) keeps a part of it; no paint or cloth is so pure.
vec3 keep_flames(vec3 graded, vec3 c) {
	float top = max(c.r, max(c.g, c.b)), low = min(c.r, min(c.g, c.b));
	float pure = clamp(1.0 - 5.0 * low / max(top, 1e-4), 0.0, 1.0);
	return mix(graded, max(graded.r, max(graded.g, graded.b)) * c / max(top, 1e-4), 0.8 * pure * pure * smoothstep(0.15, 0.5, top));
}

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE, texel = 1.0 / vec2(textureSize(view, 0));
	vec2 q = (SCREEN_UV - 0.5) * vec2(size.x / size.y, 1.0);
	float k = aim * smoothstep(sharp.x, sharp.y, length(q));
	vec3 c;
	if (k > 0.01) {
		c = read(SCREEN_UV);
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 2.39996;
			c += read(SCREEN_UV + vec2(cos(a), sin(a)) * k * 8.0 * sqrt((float(i) + 0.5) / 12.0) * texel);
		}
		c /= 13.0;
	} else c = fxaa ? smooth_edges(SCREEN_UV, texel) : read(SCREEN_UV);
	vec3 seen = c;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, 0.8);                                                              // muted colour
	c *= mix(vec3(0.93, 0.98, 1.05), vec3(1.03, 1.0, 0.95), smoothstep(0.02, 0.5, l));      // cool shadows, warmer lights
	c = mix(c, vec3(l) * vec3(0.98, 1.0, 1.02), 0.04);
	c *= mix(1.0, 0.8, smoothstep(0.45, 1.05, length(q)));                                  // vignette
	c += (noise(FRAGCOORD.xy + fract(seconds) * 91.7) - 0.5) * 0.012 * (0.4 + l);            // film grain
	c = keep_flames(agx(max(c, vec3(0.0)) * exposure), seen);
	c = mix(12.92 * c, 1.055 * pow(c, vec3(0.41666)) - 0.055, step(vec3(0.0031308), c));
	COLOR = vec4(c + (noise(FRAGCOORD.xy * 1.37 + fract(seconds * 0.61) * 57.3) - 0.5) / 255.0, 1.0);
}
