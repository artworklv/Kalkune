// One program for all light passes of a shader.
//
// The engine makes a program for each kind of pass: the light of the sky with the sun, with a lamp, the sun after a lamp, with
// and without short lights near, and each of them again for one mesh and for many instances. They differ by some #define only, and each costs the driver up to a second. Here the text of all is the
// same and asks a uniform. A mesh is drawn as one instance: shaders.js gives the place of the instance. The places in the text are those of Godot 4.7: when one is missing, the program stays as it is.
const HEAD_END = '\n#define MAX_GLOBAL_SHADER_UNIFORMS';
const LIGHT = ['USE_RADIANCE_MAP', 'BASE_PASS', 'USE_ADDITIVE_LIGHTING', 'ADDITIVE_OMNI', 'DISABLE_LIGHT_OMNI', 'DISABLE_LIGHT_DIRECTIONAL'];
const ALL_LIGHT = LIGHT.filter((n) => !n.startsWith('DISABLE_LIGHT_OMNI')), NEVER = ['ADDITIVE_SPOT', 'LIGHT_USE_PSSM2', 'LIGHT_USE_PSSM4', 'USE_LIGHTMAP', 'RENDER_MATERIAL', 'RENDER_MOTION_VECTORS', 'USE_MULTIVIEW'];
const VERTEX = [
  // the data of both kinds of light
  ['#else // ADDITIVE_DIRECTIONAL\n\nstruct DirectionalShadowData {', '#endif\n#if 1\nstruct DirectionalShadowData {'],
  ['#if defined(ADDITIVE_OMNI) || defined(ADDITIVE_SPOT)\n	// Apply normal bias at draw time', '	if (k16_omni) {\n#if 1\n	// Apply normal bias at draw time'],
  ['#else // ADDITIVE_DIRECTIONAL\n	vec3 base_normal_bias', '#endif\n	} else {\n#if 1\n	vec3 base_normal_bias'],
  ['#endif // !(defined(ADDITIVE_OMNI) || defined(ADDITIVE_SPOT))\n#endif // USE_ADDITIVE_LIGHTING', '#endif\n	}\n#endif // USE_ADDITIVE_LIGHTING'],
];
const FRAGMENT = [
  ['#if !defined(DISABLE_LIGHT_DIRECTIONAL) || (!defined(ADDITIVE_OMNI) && !defined(ADDITIVE_SPOT)) || defined(USE_SUN_SCATTER)', '#if 1'],
  ['#if defined(USE_ADDITIVE_LIGHTING) && (!defined(ADDITIVE_OMNI) && !defined(ADDITIVE_SPOT))', '#if 1'],
  ['#else // ADDITIVE_DIRECTIONAL\nstruct DirectionalShadowData {', '#endif\n#if 1\nstruct DirectionalShadowData {'],
  ['#if !defined(ADDITIVE_OMNI)\nfloat sample_shadow(', '#if 1\nfloat sample_shadow('],
  ['#else // !BASE_PASS\n	frag_color = vec4(0.0, 0.0, 0.0, alpha);\n', '	if (!k16_base) frag_color = vec4(0.0, 0.0, 0.0, alpha);\n#else\n'],
  ['#if !defined(ADDITIVE_OMNI) && !defined(ADDITIVE_SPOT)\n\n#ifndef SHADOWS_DISABLED', '	if (!k16_omni) {\n#if 1\n#ifndef SHADOWS_DISABLED'],
  ['#endif // !defined(ADDITIVE_OMNI) && !defined(ADDITIVE_SPOT)\n\n#ifdef ADDITIVE_OMNI\n	float omni_shadow', '#endif\n	} else {\n#ifdef ADDITIVE_OMNI\n	float omni_shadow'],
  ['#endif // ADDITIVE_OMNI\n\n#ifdef ADDITIVE_SPOT\n	float spot_shadow', '#endif // ADDITIVE_OMNI\n	}\n#ifdef ADDITIVE_SPOT\n	float spot_shadow'],
];

const NO_SHADOW_PASS = ['#define IN_SHADOW_PASS false\n', '#define IN_SHADOW_PASS k16_shadow\n'];
const DEPTH = [
  ['#if defined(RENDER_SHADOWS) && !defined(RENDER_SHADOWS_LINEAR)\n', '	if (k16_shadow) {\n#if 1\n'],
  ['#endif\n#endif // RENDER_MOTION_VECTORS\n\n#if defined(OVERRIDE_POSITION)', '#endif\n	}\n#endif // RENDER_MOTION_VECTORS\n\n#if defined(OVERRIDE_POSITION)'],
];

// the head of the engine has it after its first block
const MANY = '#define USE_INSTANCING\n';
const single = (text) => { const i = text.indexOf(MANY); return i >= 0 && i < 3000 ? text.slice(0, i) + text.slice(i + MANY.length) : text; };

const headOf = (text) => text.slice(0, text.indexOf(HEAD_END));
const has = (head, name) => head.includes(`#define ${name}\n`) || head.endsWith(`#define ${name}`);

const DEFINED = '\n#define samplerExternalOES';      // after the last line that the passes do not share
const DEPTH_ONLY = /^#define MODE_RENDER_DEPTH *$/m, PASS = /^(#define (MODE_RENDER_DEPTH|USE_INSTANCING))? *\n/gm;      // the engine writes some with a space at the end
/** What the engine draws with a program of the world: 'depth' = only the depth, before the picture; 'colour' = the first pass of the picture; '' = a light or a shadow. */
export function passOf(fragment) {
  const head = headOf(fragment);      // the light is before the end of the head, the kind of the pass after it
  if (DEPTH_ONLY.test(fragment.slice(0, 3000))) return has(head, 'RENDER_SHADOWS') || has(head, 'RENDER_SHADOWS_LINEAR') ? '' : 'depth';
  return has(head, 'USE_ADDITIVE_LIGHTING') && !has(head, 'BASE_PASS') ? '' : 'colour';
}
/** The text of a program without the lines that part the passes: the same for all passes of one shader. */
export const bodyOf = (text) => { const at = text.indexOf(HEAD_END), to = text.indexOf(DEFINED, at); return text.slice(at, to).replace(PASS, '') + text.slice(to); };

function rewrite(text, head, drop, add, uniforms, edits) {
  let start = head;
  for (const n of drop) start = start.replace(new RegExp(`#define ${n}(\\n|$)`), '');
  let out = `${start}\n${MANY}${add.map((n) => `#define ${n}\n`).join('')}${text.slice(head.length)}`;
  for (const [from, to] of edits) {
    if (out.split(from).length !== 2) return null;
    out = out.replace(from, () => to);
  }
  // after the precision of the engine, before the first use
  const at = out.indexOf('\nprecision highp int;\n');
  return at < 0 ? null : `${out.slice(0, at)}\nprecision highp int;\n${uniforms}${out.slice(at + 22)}`;
}

/** { vertex, fragment, flags } of the joined program for these texts of the engine, or null: this one stays alone. */
export function join(vertex, fragment) {
  vertex = single(vertex);
  fragment = single(fragment);
  const head = headOf(fragment), other = headOf(vertex);
  if (!head || !other || NEVER.some((n) => has(head, n))) return null;
  if (has(head, 'USE_ADDITIVE_LIGHTING') && !fragment.slice(0, 3000).includes('#define USE_VERTEX_LIGHTING\n') && !fragment.slice(0, 3000).includes('#define MODE_UNSHADED\n')) {
    const uniforms = 'uniform bool k16_base;\nuniform bool k16_omni;\n';
    const v = rewrite(vertex, other, LIGHT, ALL_LIGHT, uniforms, VERTEX), f = rewrite(fragment, head, LIGHT, ALL_LIGHT, uniforms, FRAGMENT);
    return v && f && { vertex: v, fragment: f, flags: { k16_base: has(head, 'BASE_PASS'), k16_omni: has(head, 'ADDITIVE_OMNI') } };
  }
  // the depth of the picture and of the sun; a lamp writes its own depth, which would slow the others down
  if (fragment.slice(0, 3000).includes('#define MODE_RENDER_DEPTH\n') && !has(head, 'RENDER_SHADOWS_LINEAR')) {
    const uniforms = 'uniform bool k16_shadow;\n';
    const v = rewrite(vertex, other, ['RENDER_SHADOWS'], [], uniforms, [NO_SHADOW_PASS, ...DEPTH]), f = rewrite(fragment, head, ['RENDER_SHADOWS'], [], uniforms, [NO_SHADOW_PASS]);
    return v && f && { vertex: v, fragment: f, flags: { k16_shadow: has(head, 'RENDER_SHADOWS') } };
  }
  // no more in common than the instances
  const v = rewrite(vertex, other, [], [], '', []), f = rewrite(fragment, head, [], [], '', []);
  return v && f && { vertex: v, fragment: f, flags: {} };
}
