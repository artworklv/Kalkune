// The texels show near the eye (owner requirement 80), as with the filter NEAREST for larger and mipmaps for smaller pictures: Godot has no
// such hint, its `filter_nearest_mipmap` also jumps between the texels far away. Where a texel is larger than a pixel the
// place moves to its middle, and the bias keeps the largest picture: else a line of a smaller one shows at each border of a texel.
#ifndef TEXELS
#define TEXELS

// (place, bias) for texture()
vec3 texel_near(vec2 uv, vec2 size) {
	vec2 at = uv * size, a = dFdx(at), b = dFdy(at);
	return max(dot(a, a), dot(b, b)) < 1.0 ? vec3((floor(at) + 0.5) / size, -8.0) : vec3(uv, 0.0);
}

// macros: a function would get each sampler with one hint only
#define TEXEL_AT(MAP, AT) texel_near(AT, vec2(textureSize(MAP, 0).xy))
#define NEAR_TEXELS(MAP, AT) texture(MAP, TEXEL_AT(MAP, AT).xy, TEXEL_AT(MAP, AT).z)
#endif
