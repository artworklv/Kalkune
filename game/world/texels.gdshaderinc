// The texels show near the eye (owner requirement 80), as with the filter NEAREST for larger and mipmaps for smaller pictures: Godot has no
// such hint, its `filter_nearest_mipmap` also jumps between the texels far away. Where a texel is larger than a pixel the
// place moves to its middle, and the bias keeps the largest picture: else a line of a smaller one shows at each border of a texel.
//
// The retro look (`retro` of the graphics) makes them larger: a picture shows as `retro_texels` texels on a side. Near the eye the
// place moves to the middle of a large texel, which takes the colour there from a mipmap two steps finer (the mean of the
// whole texel is a flat grey on concrete or grass). It only limits the place and the steps: from where a pixel covers more than a large
// texel on, the mipmaps and the anisotropy are those of the normal look, so nothing far away shimmers or changes.
#ifndef TEXELS
#define TEXELS

global uniform float retro_texels;      // 0 = the normal look

const float RETRO_FINER = 4.0;          // 2 mipmaps
const float RETRO_MOST = 8.0;           // texels of the file in a large one, on a side: an atlas of a car or a body keeps its parts

vec2 retro_cells(vec2 size) { return size / clamp(exp2(round(log2(max(size.x, size.y) / max(retro_texels, 1.0)))), 1.0, RETRO_MOST); }

// The place: the middle of the large texel, with an edge as wide as a pixel (a hard one would crawl when the eye moves).
vec2 retro_place(vec2 uv, vec2 size) {
	vec2 cells = retro_cells(size), at = uv * cells - 0.5, low = floor(at);
	return (low + clamp((at - low - 0.5) / clamp(fwidth(at), vec2(1e-5), vec2(1.0)) + 0.5, 0.0, 1.0) + 0.5) / cells;
}

// The gradients (d/dx, d/dy) for textureGrad: those of the picture, but at least a quarter of a large texel.
vec4 retro_steps(vec2 uv, vec2 size) {
	vec2 cells = min(retro_cells(size) * RETRO_FINER, size), dx = dFdx(uv), dy = dFdy(uv);
	float x = length(dx * cells), y = length(dy * cells);
	if (max(x, y) < 1.0) return vec4(1.0 / cells.x, 0.0, 0.0, 1.0 / cells.y);
	return vec4(dx * max(1.0, 1.0 / max(x, 1e-5)), dy * max(1.0, 1.0 / max(y, 1e-5)));
}

// (place, bias) for texture()
vec3 texel_near(vec2 uv, vec2 size) {
	vec2 at = uv * size, a = dFdx(at), b = dFdy(at);
	return max(dot(a, a), dot(b, b)) < 1.0 ? vec3((floor(at) + 0.5) / size, -8.0) : vec3(uv, 0.0);
}

// macros: a function would get each sampler with one hint only
#define TEXEL_AT(MAP, AT) texel_near(AT, vec2(textureSize(MAP, 0).xy))
#define RETRO_SIZE(MAP) vec2(textureSize(MAP, 0).xy)
#define RETRO_TEXELS(MAP, AT) textureGrad(MAP, retro_place(AT, RETRO_SIZE(MAP)), retro_steps(AT, RETRO_SIZE(MAP)).xy, retro_steps(AT, RETRO_SIZE(MAP)).zw)
#define RETRO_LAYER(MAP, AT, LAYER) textureGrad(MAP, vec3(retro_place(AT, RETRO_SIZE(MAP)), LAYER), retro_steps(AT, RETRO_SIZE(MAP)).xy, retro_steps(AT, RETRO_SIZE(MAP)).zw)
#define NEAR_TEXELS(MAP, AT) (retro_texels > 0.0 ? RETRO_TEXELS(MAP, AT) : texture(MAP, TEXEL_AT(MAP, AT).xy, TEXEL_AT(MAP, AT).z))
// a picture that is smooth near the eye in the normal look
#define SMOOTH_TEXELS(MAP, AT) (retro_texels > 0.0 ? RETRO_TEXELS(MAP, AT) : texture(MAP, AT))
#define SMOOTH_LAYER(MAP, AT, LAYER) (retro_texels > 0.0 ? RETRO_LAYER(MAP, AT, LAYER) : texture(MAP, vec3(AT, LAYER)))
#endif
