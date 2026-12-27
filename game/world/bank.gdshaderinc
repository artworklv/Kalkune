// The bank of fog of an ambush (module `ambush`; BANK_GLSL of autumn.js). There is one at a time: environment.gd `set_bank`.
#ifndef BANK_INC
#define BANK_INC

global uniform vec4 env_bank;             // its middle, its radius; it is 1.7 times lower than wide
global uniform vec4 env_bank_color;       // its colour (linear), its density in the middle, 1/m

// How much of it lies between the eye and `at`: 0..1. The density falls to 0 at the rim.
float env_bank_at(vec3 at, vec3 eye) {
	if (env_bank_color.a <= 0.0) return 0.0;
	vec3 s = vec3(1.0, 1.7, 1.0), a = (eye - env_bank.xyz) * s, d = (at - env_bank.xyz) * s - a;
	float len = length(d), rr = env_bank.w * env_bank.w;
	d /= max(len, 1e-3);
	float m = -dot(a, d), b2 = dot(a, a) - m * m;
	if (b2 >= rr) return 0.0;
	float h = sqrt(rr - b2), t0 = clamp(-m, -h, h), t1 = clamp(len - m, -h, h);
	float sum = (1.0 - b2 / rr) * (t1 - t0) - (t1 * t1 * t1 - t0 * t0 * t0) / (3.0 * rr);
	return 1.0 - exp(-env_bank_color.a * sum);
}
#endif
