// The light of the world for the materials of this module and of `people`; lit.gdshaderinc is the end of their `fragment()`.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#ifdef ENV_OUTPUT
#define PAINT(texel) env_linear(texel)
#include "res://world/light.gdshaderinc"
#else
#define PAINT(texel) (texel)
#endif
