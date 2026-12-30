// The lights of Godot on a surface of ENV_OUTPUT (weather.gdshaderinc). Compatibility adds a light that has a shadow AFTER
// the conversion to sRGB: srgb(a) + srgb(b) is much more than srgb(a + b). This function gives the light that makes
// the sum right: it knows the light of the surface before (`lit_base`). A light without a shadow is added before the
// conversion. The shader cannot ask which one it has, so this is a rule of the game: `light_specular` is 1 for a light
// with a shadow and 0.5 (the default of OmniLight3D) for one without.
#ifndef LIGHT_INC
#define LIGHT_INC
#ifdef LIGHT_WRAP
#define WRAP float(LIGHT_WRAP)
#else
const float WRAP = 0.0;
#endif

void light() {
	vec3 paint = ALBEDO;      // linear here
	float nl = clamp((dot(NORMAL, LIGHT) + WRAP) / (1.0 + WRAP), 0.0, 1.0);
#ifdef LAMP_THIN
	nl = dot(NORMAL, LIGHT);
	nl = nl < 0.0 ? -0.75 * nl : nl;
#endif
#ifdef LIT_FACE
	nl *= smoothstep(0.0, 0.08, dot(LIT_FACE, LIGHT));      // the relief of a face that looks away from the light takes none (as in lamp_surface)
#endif
	// in the shadow or turned away all of this gives 0
	if (nl * ATTENUATION > 0.0) {
		vec3 e = LIGHT_COLOR * ATTENUATION;
		vec3 sum = paint * (1.0 - METALLIC) * e * nl * 0.318310;
		{
			vec3 h = normalize(LIGHT + VIEW);
			float a = max(ROUGHNESS * ROUGHNESS, 0.002), a2 = a * a, nh = max(dot(NORMAL, h), 0.0), nv = max(dot(NORMAL, VIEW), 1e-3);
			float d = nh * nh * (a2 - 1.0) + 1.0;
			vec3 f0 = mix(vec3(0.04), paint, METALLIC);
			vec3 f = f0 + (1.0 - f0) * pow(1.0 - clamp(dot(LIGHT, h), 0.0, 1.0), 5.0);
			sum += f * e * nl * a2 / (3.14159 * d * d) * 0.5 / (nl * sqrt(a2 + (1.0 - a2) * nv * nv) + nv * sqrt(a2 + (1.0 - a2) * nl * nl) + 1e-4);
		}
		if (SPECULAR_AMOUNT < 0.75) SPECULAR_LIGHT += sum;
		else {
			vec3 before = lit_base * BOOST, step_up = env_srgb(before + sum * lit_clear * BOOST) - env_srgb(before);
			// the renderer multiplies by what the fog leaves and by the exposure, then converts: the inverse
			SPECULAR_LIGHT += pow((step_up + 0.055) / 1.055, vec3(2.4)) * step(vec3(1e-5), step_up) / max(lit_clear * BOOST, 1e-4);
		}
	}
}
#endif
