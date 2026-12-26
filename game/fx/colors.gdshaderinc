// ALBEDO, EMISSION and the texels of `source_color` are sRGB in the Compatibility renderer; the sums of light are linear.
#ifndef COLORS_INC
#define COLORS_INC
vec3 to_linear(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
vec3 to_srgb(vec3 c) { return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0)); }
#endif
