// The ambient occlusion of the engine reads the depth at 12 places round each pixel, far apart: on a Mac it was the dearest pass of a flat.
// Here a pixel reads 6 of the 12, its neighbours the other 6, and the 4 pixels of a square share what they found. The square
// is the one that the card draws at once, so this needs no other pass. A pixel at an edge keeps its own answer: the wall behind has no part in it.
// A pixel of the sky (depth 0) and one behind the black ring of a sight (depth 1, `mask` of occlusion.js) read nothing: the sum of the sky is 0 anyway.
// The places in the text are those of Godot 4.7: when one is missing, the program stays as it is.
const GRID = 'const int notch_01';      // before it is the text of the finer levels, which looks alike
const EDITS = [
  ['	for (int j = sample_width; --j >= 0;) {\n', '	if (depth > 0.0 && depth < 1.0) for (int j = sample_width; --j >= 0;) {\n'],
  ['	float occlusion = 0.0f;\n', '	float occlusion = 0.0f;\n	int k16_odd = (int(gl_FragCoord.x) + int(gl_FragCoord.y)) & 1;\n'],
  ['		vec2 duv = (float(o) - sample_mid) * rcos + base_duv;\n		for (int i = sample_width - o - o; --i >= 0;) {', '		vec2 duv = (float(o) - sample_mid + float(k16_odd ^ (j & 1))) * rcos + base_duv;\n		for (int i = (sample_width - o - o) / 2; --i >= 0;) {'],
  ['			duv += rcos;', '			duv += 2.0 * rcos;'],
  ['	occlusion *= ssao_intensity * average_samples;\n', `	vec2 k16_half = fract(gl_FragCoord.xy * 0.5);
	bvec2 k16_first = equal(lessThan(k16_half, vec2(0.5)), bvec2(dFdx(k16_half.x) > 0.0, dFdy(k16_half.y) > 0.0));
	occlusion += (k16_first.x ? 0.5 : -0.5) * dFdx(occlusion) * (1.0 - smoothstep(0.02, 0.06, abs(dFdx(depth)) / max(depth, 1e-6)));
	occlusion += (k16_first.y ? 0.5 : -0.5) * dFdy(occlusion) * (1.0 - smoothstep(0.02, 0.06, abs(dFdy(depth)) / max(depth, 1e-6)));
	occlusion *= 2.0 * ssao_intensity * average_samples;
`],
];

/** The text is that of the last pass of the engine for a view. */
export const isLast = (fragment) => fragment.includes('float s4ao(');

/** The text of the last pass of the engine with half of the samples, or the text itself. */
export function shareOcclusion(fragment) {
  const at = fragment.indexOf(GRID);
  if (at < 0 || !/^#define USE_SSAO_MED$/m.test(fragment)) return fragment;
  let out = fragment.slice(at);
  for (const [from, to] of EDITS) {
    if (out.split(from).length !== 2) return fragment;
    out = out.replace(from, () => to);
  }
  return fragment.slice(0, at) + out;
}
