// The end of `fragment()` of the bodies, the torn parts and the things of the quests: the weather and the light on `color` (PAINT of
// a texture), `roughness`, `metallic`; `shine` = its own light; GRAIN = the texel of a normal map; FACE = the way of the surface in the game.
#ifndef FACE
#define FACE normalize(game_normal)
#endif
	vec3 face = FACE, bump = vec3(0.0);
	env_surface(game_at, face, vec4(1.0), false, color, roughness, metallic, bump);
#ifdef GRAIN
	NORMAL = env_relief(NORMAL, VERTEX, UV, GRAIN.rg, 1.0);
#endif
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, FRONT_FACING ? face : -face, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky) + shine;
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
