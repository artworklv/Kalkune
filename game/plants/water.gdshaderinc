// The waters of the game (pond.js of the old game): WATER_POND the pond in the yard, duckweed and floating leaves; WATER_RIVER deep
// everywhere; WATER_LAKE clear at the shore, the banks mirrored in it; WATER_FLOW running brown water, its vertex colour is
// (depth / 4 m, 0.5 + the speed along x and z / 2 m/s). The vertex colour of the others is the depth. No collision: a player wades.
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#ifdef WATER_LAKE
#include "res://world/mirror.gdshaderinc"
#endif

varying vec3 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float pondHash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float pondNoise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(pondHash(i), pondHash(i + vec2(1.0, 0.0)), f.x), mix(pondHash(i + vec2(0.0, 1.0)), pondHash(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec2 pondGrad(vec2 p) {
  const float e = 0.07;
  return vec2(pondNoise(p + vec2(e, 0.0)) - pondNoise(p - vec2(e, 0.0)), pondNoise(p + vec2(0.0, e)) - pondNoise(p - vec2(0.0, e))) / (2.0 * e);
}
// one floating leaf per cell: a narrow willow leaf or a rounder leaf of the yard, turned at random; 1 inside it
float pondLeaf(vec2 p, float scale, float density, inout vec3 col) {
  vec2 q = p * scale, c = floor(q), f = fract(q) - (vec2(pondHash(c + 3.1), pondHash(c + 7.7)) * 0.5 + 0.25);
  float a = pondHash(c + 11.3) * 6.2832, narrow = step(0.35, pondHash(c + 2.9));
  vec2 d = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * f;
  d.y *= mix(1.8, 4.2, narrow);
  float m = step(1.0 - density, pondHash(c)) * (1.0 - smoothstep(0.13, 0.17, length(d)));
  float t = pondHash(c + 1.3);
  vec3 lc = t < 0.45 ? vec3(0.40, 0.30, 0.035) : t < 0.75 ? vec3(0.22, 0.13, 0.03) : vec3(0.12, 0.10, 0.03);
  col = mix(col, lc, m);
  return m;
}

void fragment() {
	vec3 color;
	float alpha;
#ifdef WATER_RIVER
	float pDepth = 1.0;
#else
	float pDepth = COLOR.r;                       // metres of water (build_pond.py)
#endif
#ifdef WATER_LAKE
	pDepth = COLOR.r * 8.0;                       // build_lake.py DEEP
#endif
	vec2 pP = at.xz;
#ifdef WATER_FLOW
	pDepth = COLOR.r * 4.0;                       // detail_water.py DEEP
	vec2 pVel = (COLOR.gb - 0.5) * 2.0;           // m/s
	// the picture runs with the water: two copies, half a period apart; each starts again while the other one shows
	float pPh = fract(env_state.x * 0.3), pPh2 = fract(env_state.x * 0.3 + 0.5), pMix = abs(1.0 - 2.0 * pPh);
	vec2 pA = pP - pVel * (pPh - 0.5) / 0.3, pB = pP - pVel * (pPh2 - 0.5) / 0.3 + 7.31;
#endif
	// duckweed (the owner's photo): a mat of fronds over half of the water, more at the shore, with gaps of open
	// water; the fronds are a fine noise that fades out far away (no flicker)
	vec2 pR = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * pP;            // turned: no edges along the axes of the noise
	float pWeed = 0.55 * pondNoise(pP * 0.42 + 3.1) + 0.3 * pondNoise(pR * 1.3 + 9.4) + 0.15 * pondNoise(pR.yx * 3.7);
	pWeed = smoothstep(0.45, 0.55, pWeed + 0.3 * (1.0 - smoothstep(0.04, 0.45, pDepth)));
#ifndef WATER_POND
	pWeed = 0.0;
#endif
	float pFw = length(fwidth(pP));                       // metres of water in one pixel
	float pFar = smoothstep(0.02, 0.09, pFw);
	float pSpeck = 0.6 * mix(pondNoise(pR * 26.0), 0.5, smoothstep(0.01, 0.03, pFw)) + 0.4 * mix(pondNoise(pP * 61.0), 0.5, smoothstep(0.004, 0.012, pFw));
	// small gaps of open water in the mat
	float pGap = 0.6 * pondNoise(pR * 4.3 + 4.0) + 0.4 * pondNoise(pR.yx * 9.1 + 1.7);
	pWeed *= mix(smoothstep(0.24, 0.34, pGap), 1.0, pFar);
	vec3 pCol = mix(vec3(0.045, 0.040, 0.022), vec3(0.010, 0.014, 0.008), smoothstep(0.0, 0.5, pDepth));
	pCol = mix(pCol, mix(vec3(0.020, 0.030, 0.007), vec3(0.052, 0.062, 0.016), pSpeck), pWeed);
#ifdef WATER_RIVER
	float pLeaf = pondLeaf(pP, 3.1, 0.03 * (1.0 - 0.8 * pFar), pCol);
#else
	float pLeaf = pondLeaf(pP, 3.1, (0.12 + 0.25 * (1.0 - smoothstep(0.05, 0.6, pDepth))) * (1.0 - 0.8 * pFar), pCol);
	pLeaf = max(pLeaf, pondLeaf(pP + 0.41, 5.3, 0.1 * (1.0 - pFar), pCol));
#endif
	float pFlat = max(pWeed, pLeaf);
	color = pCol;
	alpha = smoothstep(0.0, 0.12, pDepth) * mix(0.93, 1.0, pFlat);
#ifdef WATER_LAKE
	{
		// clear water: the bottom shows through; the way of the view through the water takes the light (red first)
		vec3 pV = normalize(CAMERA_POSITION_WORLD - at);
		float pWay = pDepth / max(0.32, sqrt(1.0 - (1.0 - pV.y * pV.y) / 1.77));      // refracted
		float pMurk = 1.0 - exp(-0.55 * pWay);
		vec3 pBody = mix(vec3(0.052, 0.074, 0.036), vec3(0.006, 0.026, 0.024), smoothstep(0.3, 4.5, pDepth));
		pBody *= 0.85 + 0.3 * pondNoise(pP * 0.021 + 5.0);
		float pLv = pondLeaf(pP, 2.3, 0.10 * (1.0 - smoothstep(0.1, 1.3, pDepth)) * (1.0 - pFar), pBody);
		pFlat = pLv;
		color = pBody;
		alpha = max(pLv, smoothstep(0.0, 0.05, pDepth) * mix(0.10, 1.0, pMurk));
	}
#endif
#ifdef WATER_FLOW
	{
		// brown bog water: the bed shows through where it is shallow
		vec3 pV = normalize(CAMERA_POSITION_WORLD - at);
		float pWay = pDepth / max(0.32, sqrt(1.0 - (1.0 - pV.y * pV.y) / 1.77));      // refracted
		float pMurk = 1.0 - exp(-2.1 * pWay), pV2 = length(pVel);
		vec3 pBody = mix(vec3(0.050, 0.038, 0.018), vec3(0.012, 0.014, 0.009), smoothstep(0.05, 0.9, pDepth));
		// the chambers of the mill (detail_mill.py): silt hangs in the water that stands there
		float pSilt = 1.0 - smoothstep(9.0, 13.0, distance(at.xz, vec2(788.0, -769.0)));
		pBody = mix(pBody, vec3(0.105, 0.088, 0.036), 0.85 * pSilt);
		pMurk = max(pMurk, 0.62 * pSilt);
		// the leaves of the year: they drift with the water and gather where it stands still
		vec3 pC0 = pBody, pC1 = pBody;
		float pStill = 1.0 - smoothstep(0.03, 0.25, pV2), pLd = mix(0.035, 0.16, pStill) * (1.0 - pFar);
		float pL0 = pondLeaf(pA, 4.1, pLd, pC0), pL1 = pondLeaf(pB, 4.1, pLd, pC1);
		pBody = mix(pC0, pC1, pMix);
		pFlat = mix(pL0, pL1, pMix);
		// threads of foam on the quick shallows
		vec2 pDir = pV2 > 0.01 ? pVel / pV2 : vec2(1.0, 0.0);
		vec2 pS0 = vec2(dot(pA, pDir) * 0.9, dot(pA, vec2(-pDir.y, pDir.x)) * 7.0), pS1 = vec2(dot(pB, pDir) * 0.9, dot(pB, vec2(-pDir.y, pDir.x)) * 7.0);
		float pFoam = mix(pondNoise(pS0), pondNoise(pS1), pMix);
		pFoam = smoothstep(0.80, 0.97, pFoam) * smoothstep(0.35, 0.8, pV2) * (1.0 - smoothstep(0.12, 0.45, pDepth)) * (1.0 - pFar) * 0.5;
		pBody = mix(pBody, vec3(0.42, 0.40, 0.34), pFoam);
		color = pBody;
		alpha = smoothstep(0.0, 0.03, pDepth) * max(max(pFlat, pFoam), mix(0.12, 1.0, pMurk));
	}
#endif
	float roughness = mix(0.035, 0.92, pFlat), metallic = 0.0;
	{
		// ripples that the wind drives, rain rings; none on the duckweed and the leaves
		float t = env_state.x;
		vec2 g = (pondGrad(pP * 1.4 + vec2(t * 0.30, t * 0.17)) * 0.6 + pondGrad(pP * 3.7 - vec2(t * 0.45, -t * 0.21)) * 0.4) * 0.05 * (0.35 + 0.65 * env_state.y);
#ifdef WATER_LAKE
		// open water: waves that the wind drives over the lake, calm lanes, still water in the shallows
		float lFw = length(fwidth(pP)), lCalm = smoothstep(0.25, 0.7, pondNoise(pP * 0.013 + vec2(t * 0.004, 0.0)));
		g = (pondGrad(pP * 0.55 + vec2(t * 0.42, t * 0.25)) * 0.9 * (1.0 - smoothstep(0.5, 2.0, lFw))
			+ pondGrad(pP * 1.7 + vec2(t * 0.75, t * 0.36)) * 0.55 * (1.0 - smoothstep(0.15, 0.6, lFw))
			+ pondGrad(pP * 4.9 - vec2(t * 0.9, -t * 0.5)) * 0.3 * (1.0 - smoothstep(0.05, 0.2, lFw)))
			* 0.075 * (0.35 + 0.65 * env_state.y) * mix(0.3, 1.0, lCalm) * smoothstep(0.02, 0.9, pDepth);
#endif
#ifdef WATER_FLOW
		{
			// the surface of running water: ripples stretched along the stream, rougher where it is quick and shallow
			float fw = length(fwidth(pP)), v2 = length(pVel), quick = smoothstep(0.08, 0.7, v2);
			vec2 dir = v2 > 0.01 ? pVel / v2 : vec2(1.0, 0.0), side = vec2(-dir.y, dir.x);
			vec2 qA = vec2(dot(pA, dir) * 1.6, dot(pA, side) * 4.2), qB = vec2(dot(pB, dir) * 1.6, dot(pB, side) * 4.2);
			vec2 s0 = pondGrad(qA) + 0.6 * pondGrad(qA * 2.3 + 3.7), s1 = pondGrad(qB) + 0.6 * pondGrad(qB * 2.3 + 3.7);
			vec2 s2 = mix(s0, s1, pMix) * (1.0 - smoothstep(0.06, 0.35, fw));
			float amp = 0.085 * quick * (0.5 + 0.9 * (1.0 - smoothstep(0.1, 0.6, pDepth)));
			g = g * mix(0.7, 0.35, quick) + (dir * s2.x * 0.5 + side * s2.y) * amp;
			g *= smoothstep(0.0, 0.05, pDepth);
		}
#endif
		vec2 rp = pP * 2.4, rc = floor(rp);
		vec2 dv = fract(rp) - (vec2(pondHash(rc), pondHash(rc + 17.0)) * 0.6 + 0.2);
		float ph = fract(t * 0.9 + pondHash(rc + 5.0)), r = length(dv);
		float ring = sin((r - ph * 0.42) * 75.0) * (1.0 - ph) * (1.0 - smoothstep(0.0, 0.07, abs(r - ph * 0.42)));
		g += dv / max(r, 1e-4) * ring * 0.25 * env_state.y;
		g *= 1.0 - pFlat;
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(g.x, 0.0, g.y));
	}
	float sky, edge = smoothstep(0.0, 0.05, pDepth);
	mat3 to_game = mat3(INV_VIEW_MATRIX);
	vec3 n = to_game * NORMAL, lamp = lamp_surface(at, vec3(0.0, 1.0, 0.0), n, to_game * VIEW, color, roughness, metallic, sky);
	ENV_OUTPUT(at, color, roughness, metallic, sky, lamp)
#if defined(WATER_LAKE) || defined(WATER_FLOW)
	// the mirror of the surface hides the bottom: more alpha where the water reflects
	float whole = alpha + (1.0 - alpha) * (0.02 + 0.98 * pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 5.0)) * edge, part = alpha / max(whole, 1e-3);
	ALBEDO = env_srgb(color * part);
	EMISSION = env_srgb(lamp * part);
	alpha = whole;
#endif
#ifdef WATER_LAKE
	// the banks, the reeds and the houses in the water; else the sky. Not for a diver: no ray goes up from the lower side, it gave upright stripes
	if (CAMERA_POSITION_WORLD.y > at.y) {
		vec3 ray = reflect(normalize(at - CAMERA_POSITION_WORLD), normalize(mix(vec3(0.0, 1.0, 0.0), n, 0.55)));
		ray.y = max(ray.y, 0.004);
		float first = 0.25 + 0.012 * distance(at, CAMERA_POSITION_WORLD);
		vec4 seen = mirror(VERTEX, mat3(VIEW_MATRIX) * normalize(ray), PROJECTION_MATRIX, INV_PROJECTION_MATRIX, BOOST,
			first * (0.6 + 0.8 * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))), 1.27, 22, vec2(900.0, 1000.0));
		RADIANCE = vec4(seen.rgb, seen.a * (1.0 - pFlat));
	}
#endif
	ALPHA = alpha;
}

#include "res://world/light.gdshaderinc"
