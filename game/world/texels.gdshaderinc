// The texels show near the eye (owner requirement 80), as with the filter NEAREST for larger and mipmaps for smaller pictures: Godot has no
// such hint, its `filter_nearest_mipmap` also jumps between the texels far away. Where a texel is larger than a pixel the
// place moves to its middle; the gradients stay those of the surface, so no line shows at the border of a texel.
#ifndef TEXELS
#define TEXELS

vec2 texel_middle(vec2 uv, vec2 size, vec2 dx, vec2 dy) {
	vec2 a = dx * size, b = dy * size;
	return max(dot(a, a), dot(b, b)) < 1.0 ? (floor(uv * size) + 0.5) / size : uv;
}

// a macro: a function would get each sampler with one hint only
#define NEAR_TEXELS(MAP, AT) textureGrad(MAP, texel_middle(AT, vec2(textureSize(MAP, 0).xy), dFdx(AT), dFdy(AT)), dFdx(AT), dFdy(AT))
#endif
