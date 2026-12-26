// The end of `fragment()` of the bodies, the torn parts and the things of the quests: the weather and the light on `color` (PAINT of
// a texture), `roughness`, `metallic`; `shine` = its own light; GRAIN = the texel of a normal map. The block with ENV_OUTPUT is the
// light of the module `environment`, the other one is for the time before it.
#ifdef ENV_OUTPUT
	vec3 face = normalize(game_normal), bump = vec3(0.0);
	env_surface(game_at, face, vec4(1.0), false, color, roughness, metallic, bump);
#ifdef GRAIN
	NORMAL = env_relief(NORMAL, VERTEX, UV, GRAIN.rg, 1.0);
#endif
	float sky;
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 lamp = lamp_surface(game_at, FRONT_FACING ? face : -face, to_game * NORMAL, to_game * VIEW, color, roughness, metallic, sky) + shine;
	ENV_OUTPUT(game_at, color, roughness, metallic, sky, lamp)
#else
	weather(game_at, game_normal, color, roughness);
	ALBEDO = color;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = lamplight(game_at, game_normal, color) + shine;
#ifdef GRAIN
	NORMAL_MAP = GRAIN;
#endif
#endif
