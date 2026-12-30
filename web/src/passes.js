// One program for all light passes of a shader.
//
// The engine makes a program for each kind of pass: the light of the sky with the sun, with a lamp, the sun after a lamp, with
// and without short lights near, and each of them again for one mesh and for many instances. They differ by some #define only, and each costs the driver up to a second. Here the text of all is the
// same and asks a uniform. A mesh is drawn as one instance: shaders.js gives the place of the instance. The places in the text are those of Godot 4.7: when one is missing, the program stays as it is.
const HEAD_END = '\n#define MAX_GLOBAL_SHADER_UNIFORMS';
const LIGHT = ['USE_RADIANCE_MAP', 'BASE_PASS', 'USE_ADDITIVE_LIGHTING', 'ADDITIVE_OMNI', 'DISABLE_LIGHT_OMNI', 'DISABLE_LIGHT_DIRECTIONAL'];
const ALL_LIGHT = LIGHT.filter((n) => !n.startsWith('DISABLE_LIGHT_OMNI')), NEVER = ['ADDITIVE_SPOT', 'LIGHT_USE_PSSM2', 'LIGHT_USE_PSSM4', 'USE_LIGHTMAP', 'RENDER_MATERIAL', 'RENDER_MOTION_VECTORS', 'USE_MULTIVIEW'];
// At night a thing near a lamp was drawn once for the lamp and once more, with its whole material, for the moon. The first pass can do both:
// `k16_sun` is true there while the engine draws such passes for the sun, and shaders.js leaves those out. Our only light with a shadow
// for the whole world is the last of the list. Each light goes to sRGB alone, as in 2 passes.
const SUN = 'uint(MAX_DIRECTIONAL_LIGHT_DATA_STRUCTS) - 1u';
const SUN_COORD = `	k16_sun_coord = vec4(0.0);
	if (k16_sun) {
		vec3 k16_n = normalize(normal_interp);
		vec3 k16_shift = k16_n * (1.0 - max(0.0, dot(directional_shadows[${SUN}].direction, -k16_n))) * directional_shadows[${SUN}].shadow_normal_bias.x;
		k16_sun_coord = directional_shadows[${SUN}].shadow_matrix1 * vec4(vertex_interp + k16_shift, 1.0);
	}
`;
const SUN_LIGHT = `	if (k16_sun && scene_data_block.data.directional_shadow_count > uint(0) && directional_lights[${SUN}].energy > 0.0 && bool(directional_lights[${SUN}].mask & layer_mask)) {
		float k16_shade = 1.0;
#ifndef SHADOWS_DISABLED
		k16_shade = sample_shadow(directional_shadow_atlas, directional_shadows[${SUN}].shadow_atlas_pixel_size, k16_sun_coord);
		k16_shade = mix(k16_shade, 1.0, smoothstep(directional_shadows[${SUN}].fade_from, directional_shadows[${SUN}].fade_to, vertex.z));
		k16_shade = mix(1.0, k16_shade, directional_lights[${SUN}].shadow_opacity);
#endif
		if (k16_shade > 0.0) {
			diffuse_light = vec3(0.0);
			specular_light = vec3(0.0);
			light_compute(normal, normalize(directional_lights[${SUN}].direction), normalize(view), directional_lights[${SUN}].size, directional_lights[${SUN}].color * directional_lights[${SUN}].energy, true, k16_shade, f0, roughness, metallic, directional_lights[${SUN}].specular, albedo, alpha, screen_uv,
#ifdef LIGHT_BACKLIGHT_USED
				backlight,
#endif
#ifdef LIGHT_RIM_USED
				rim, rim_tint,
#endif
#ifdef LIGHT_CLEARCOAT_USED
				clearcoat, clearcoat_roughness, geo_normal,
#endif
#ifdef LIGHT_ANISOTROPY_USED
				binormal, tangent, anisotropy,
#endif
				diffuse_light, specular_light);
			additive_light_color = diffuse_light * albedo * (1.0 - metallic) + specular_light;
#ifndef FOG_DISABLED
			additive_light_color *= (1.0 - fog.a);
#endif
			additive_light_color *= exposure;
#ifdef APPLY_TONEMAPPING
			additive_light_color = apply_tonemapping(additive_light_color);
#endif
			frag_color.rgb += linear_to_srgb(additive_light_color);
		}
	}
`;
const VERTEX = [
  ['out highp vec4 shadow_coord;\n', 'out highp vec4 shadow_coord;\nout highp vec4 k16_sun_coord;\n'],
  // the data of both kinds of light
  ['#else // ADDITIVE_DIRECTIONAL\n\nstruct DirectionalShadowData {', '#endif\n#if 1\nstruct DirectionalShadowData {'],
  ['#if defined(ADDITIVE_OMNI) || defined(ADDITIVE_SPOT)\n	// Apply normal bias at draw time', '	if (k16_omni) {\n#if 1\n	// Apply normal bias at draw time'],
  ['#else // ADDITIVE_DIRECTIONAL\n	vec3 base_normal_bias', `#endif\n${SUN_COORD}	} else {\n#if 1\n	vec3 base_normal_bias`],
  ['#endif // !(defined(ADDITIVE_OMNI) || defined(ADDITIVE_SPOT))\n#endif // USE_ADDITIVE_LIGHTING', '#endif\n	}\n#endif // USE_ADDITIVE_LIGHTING'],
];
// A thing is drawn once more, with its whole material, for each lamp with a shadow near it, and for the sun after them. Most of these
// pixels are behind a wall or outside of the range, and their light is 0: here the shadow is read first, and such a pixel ends. A pixel
// goes on when one beside it has light, because that one needs its neighbours for the mip levels of its textures.
const DARK = `	if (!k16_base) {
		float k16_lit = 0.0;
		if (k16_omni) {
			if (length(omni_lights[omni_light_index].position - vertex_interp) * omni_lights[omni_light_index].inv_radius < 1.0) {
				vec3 k16_ray = (positional_shadows[positional_shadow_index].shadow_matrix * vec4(shadow_coord.xyz, 1.0)).xyz;
				k16_lit = mix(1.0, texture(omni_shadow_texture, vec4(k16_ray, 1.0 - length(k16_ray) * omni_lights[omni_light_index].inv_radius)), omni_lights[omni_light_index].shadow_opacity);
			}
		} else if (directional_lights[directional_shadow_index].energy > 0.0) {
			k16_lit = sample_shadow(directional_shadow_atlas, directional_shadows[directional_shadow_index].shadow_atlas_pixel_size, shadow_coord);
			k16_lit = mix(k16_lit, 1.0, smoothstep(directional_shadows[directional_shadow_index].fade_from, directional_shadows[directional_shadow_index].fade_to, vertex_interp.z));
			k16_lit = mix(1.0, k16_lit, directional_lights[directional_shadow_index].shadow_opacity);
		}
		if (k16_lit + abs(dFdx(k16_lit)) + abs(dFdy(k16_lit)) == 0.0) {
			frag_color = vec4(0.0);
			return;
		}
	}
`;
const BEGIN = '	vec3 albedo = vec3(1.0);\n	vec3 backlight = vec3(0.0);\n';
const FRAGMENT = [
  ['in highp vec4 shadow_coord;\n', 'in highp vec4 shadow_coord;\nin highp vec4 k16_sun_coord;\n'],
  ['	frag_color.rgb += additive_light_color;\n', `	frag_color.rgb += additive_light_color;\n${SUN_LIGHT}`],
  [BEGIN, `#ifndef SHADOWS_DISABLED\n${DARK}#endif\n${BEGIN}`],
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

// A material with two sides turns the normal of its back round. One whose back is not drawn never sees one, so it can have the same text.
const SIDES = '#define DO_SIDE_CHECK\n', PLACE = '\n#define samplerExternalOES';
const sided = (text) => { const out = text.replace(SIDES, ''), at = out.indexOf(PLACE); return at < 0 ? text : `${out.slice(0, at + 1)}${SIDES}${out.slice(at + 1)}`; };

const SPACE = /^#define MODE_RENDER_DEPTH +$/m, tidy = (text) => text.replace(SPACE, '#define MODE_RENDER_DEPTH');      // the engine writes both, and each text is a program

// A lamp near a thing without light (the flash of a gun, smoke, a tracer) is another text for the engine, but no line that it runs is different. Such a program was
// made at the first shot under a lamp, and the picture stood for 0.1 s.
const NO_SUN = '#define DISABLE_LIGHT_DIRECTIONAL\n', NO_LAMP = '#define DISABLE_LIGHT_OMNI\n';
const unlit = (text) => { const top = text.slice(0, 3000); return top.includes('#define MODE_UNSHADED\n') && !top.includes(NO_LAMP) ? text.replace(NO_SUN, NO_SUN + NO_LAMP) : text; };

/** { vertex, fragment, flags } of the joined program for these texts of the engine, or null: this one stays alone. */
export function join(vertex, fragment) {
  vertex = unlit(tidy(vertex));
  fragment = unlit(tidy(fragment));
  vertex = sided(single(vertex));
  fragment = sided(single(fragment));
  const head = headOf(fragment), other = headOf(vertex);
  if (!head || !other || NEVER.some((n) => has(head, n))) return null;
  if (has(head, 'USE_ADDITIVE_LIGHTING') && !fragment.slice(0, 3000).includes('#define USE_VERTEX_LIGHTING\n') && !fragment.slice(0, 3000).includes('#define MODE_UNSHADED\n')) {
    const uniforms = 'uniform bool k16_base;\nuniform bool k16_omni;\nuniform bool k16_sun;\n';
    const v = rewrite(vertex, other, LIGHT, ALL_LIGHT, uniforms, VERTEX), f = rewrite(fragment, head, LIGHT, ALL_LIGHT, uniforms, FRAGMENT);
    return v && f && { vertex: v, fragment: f, flags: { k16_base: has(head, 'BASE_PASS'), k16_omni: has(head, 'ADDITIVE_OMNI'), k16_sun: false } };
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

// Most materials neither move their vertices nor have holes: their depth is that of the mesh alone. The engine makes a program of each of
// them for it, with the whole code of the material. Here they get one for all, without this code. The place of a vertex has the same formula
// as in the program of the colours, and the engine says `invariant gl_Position`: the depths are equal to the last bit.
const HOLE = /if \(alpha < \w+\) \{\n\t\tdiscard;\n\t\}/g;      // those of the engine for ALPHA_SCISSOR and the like, which `OWN_PLACE` excludes
const OWN_PLACE = /^#define (OVERRIDE_POSITION|SKIP_TRANSFORM_USED|VERTEX_WORLD_COORDS_USED|Z_CLIP_SCALE_USED|USE_OPAQUE_PREPASS|ALPHA_\w+_USED|RENDER_SHADOWS_LINEAR|USE_MULTIVIEW) *$/m;
const MOVES = /\b(vertex|model_matrix|modelview|projection_matrix)\b(\.\w+|\[\d\])*\s*[-+*/]?=(?!=)|\bm_\w+\([^;]*\bvertex\b/;
const CUTS = [
  [/^#define (\w+_USED|DO_SIDE_CHECK|SPECULAR_\w+|AMBIENT_\w+|FOG_DISABLED|MODE_UNSHADED|SHADOWS_DISABLED) *\n/gm, ''],
  [/#ifdef MATERIAL_UNIFORMS_USED\n[^]*?\n#endif\n/, ''],
  [/(\nout highp vec4 prev_clip_position;\n#endif\n)[^]*?(\n\/\* clang-format on \*\/\ninvariant gl_Position;)/, '$1$2'],
];
const CODE = /(\n\tfloat point_size = 1\.0;\n)([^]*?)(\n\tgl_PointSize = point_size;\n)/;
const NOTHING = '#version 300 es\n#define MODE_RENDER_DEPTH\nprecision highp float;\nlayout(location = 0) out vec4 frag_color;\nvoid main() { frag_color = vec4(1.0); }\n';
/** { vertex, fragment, flags } of the depth that all plain materials share, or null: this material has its own. */
export function plainDepth(vertex, fragment) {
  if (!DEPTH_ONLY.test(fragment.slice(0, 3000)) || OWN_PLACE.test(vertex.slice(0, 3000)) || fragment.replace(HOLE, '').includes('discard')) return null;
  const code = CODE.exec(vertex);
  if (!code || MOVES.test(code[2])) return null;
  let text = vertex.replace(CODE, '$1$3');
  for (const [from, to] of CUTS) text = text.replace(from, to);
  const both = join(text, fragment);
  return both && 'k16_shadow' in both.flags ? { ...both, fragment: NOTHING } : null;
}

// The driver of NVIDIA writes a loop with a constant end as many copies of its body, and works on them for a quarter of the time of a
// program. An end with a uniform, which is always 0, leaves it a loop.
const LOOP = /\(m_i < (\d+)\)/g, PRECISION = '\nprecision highp int;\n';
export function steady(text) {
  const out = text.replace(LOOP, '(m_i < ($1 + k16_zero))');
  return out === text || !text.includes(PRECISION) ? text : out.replace(PRECISION, `${PRECISION}uniform int k16_zero;\n`);
}
