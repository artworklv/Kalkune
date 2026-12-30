import { expect, test } from 'bun:test';
import { join, plainDepth } from '../src/passes.js';

// the lines of the depth pass of Godot 4.7 where passes.js cuts; `code` = what the material does with a vertex, `holes` = with a pixel
const depth = ({ defines = [], uniforms = '', globals = '', code = '', holes = '', shadow = false } = {}) => {
  const head = `#version 300 es\n#define DISABLE_FOG\n${shadow ? '#define RENDER_SHADOWS\n' : ''}#define USE_INSTANCING\n\n#define MAX_GLOBAL_SHADER_UNIFORMS 256\n#define MODE_RENDER_DEPTH\n${defines.map((d) => `#define ${d}\n`).join('')}\n#define samplerExternalOES sampler2D
precision highp float;\nprecision highp int;\n#if defined(RENDER_SHADOWS) || defined(RENDER_SHADOWS_LINEAR)\n#define IN_SHADOW_PASS true\n#else\n#define IN_SHADOW_PASS false\n#endif\nuniform SceneDataBlock { vec4 a; } b;
#ifdef MATERIAL_UNIFORMS_USED\n\n/* clang-format off */\nlayout(std140) uniform MaterialUniforms {\n${uniforms}\n};\n/* clang-format on */\n\n#endif\n`;
  return [`${head}
/* clang-format off */

#if defined(RENDER_MOTION_VECTORS)
out highp vec4 clip_position;
out highp vec4 prev_clip_position;
#endif

${globals}
/* clang-format on */
invariant gl_Position;
void vertex_shader() {
	float point_size = 1.0;

	{
${code}
	}

	gl_PointSize = point_size;

	vertex = (modelview * vec4(vertex, 1.0)).xyz;
#ifndef RENDER_MOTION_VECTORS
#if defined(RENDER_SHADOWS) && !defined(RENDER_SHADOWS_LINEAR)
	vertex_interp += vertex_interp * scene_data_input.shadow_bias / light_length_sq;
#endif
#endif // RENDER_MOTION_VECTORS

#if defined(OVERRIDE_POSITION)
	clip_position_output = position;
#endif
}`, `${head}
layout(location = 0) out vec4 frag_color;
void main() {
${holes}
#if defined(ALPHA_SCISSOR_USED)
	if (alpha < alpha_scissor_threshold) {
		discard;
	}
#endif
}`];
};
const plain = (o) => plainDepth(...depth(o));

test('the depth of materials that neither move nor have holes is one program', () => {
  const wall = plain({ defines: ['NORMAL_USED', 'UV_USED', 'DO_SIDE_CHECK', 'MATERIAL_UNIFORMS_USED'], uniforms: 'uint m_a;', globals: 'out vec3 m_at;', code: '		m_at=(model_matrix * vec4(vertex, 1.0)).xyz;' });
  const roof = plain({ defines: ['NORMAL_USED', 'COLOR_USED'], globals: 'uniform sampler2D m_map;\nout vec3 m_n;', code: '		m_n=normal;' }), none = plain();
  expect([wall.vertex, wall.fragment]).toEqual([none.vertex, none.fragment]);
  expect([roof.vertex, roof.fragment]).toEqual([none.vertex, none.fragment]);
  expect(none.vertex).toContain('invariant gl_Position;');
  expect(none.vertex).toContain('vertex = (modelview * vec4(vertex, 1.0)).xyz;');
  // the shadow of the sun moves the vertex a little: the same text with a switch
  const shade = plain({ shadow: true });
  expect([shade.vertex, shade.flags, none.flags]).toEqual([none.vertex, { k16_shadow: true }, { k16_shadow: false }]);
});

test('a material that moves its vertices or has holes keeps its own depth', () => {
  for (const code of ['		vertex=vec3(0.0,0.0,0.0);', '		vertex.y-=m_p.y;', '		m_bend(vertex, normal);', '		vertex.xz+=vec2(1.0);', '		modelview=mat4(1.0);']) expect(plain({ code })).toBe(null);
  for (const define of ['OVERRIDE_POSITION', 'ALPHA_SCISSOR_USED', 'SKIP_TRANSFORM_USED', 'VERTEX_WORLD_COORDS_USED', 'Z_CLIP_SCALE_USED']) expect(plain({ defines: [define] })).toBe(null);
  expect(plain({ holes: '	if (m_dug(m_at)) \n		{\n			discard;\n		}' })).toBe(null);
});

test('a material with one side and one with two sides have the same text', () => {
  const one = join(...depth({ code: '		vertex=vec3(0.0);' })), two = join(...depth({ defines: ['DO_SIDE_CHECK'], code: '		vertex=vec3(0.0);' }));
  expect([two.vertex, two.fragment]).toEqual([one.vertex, one.fragment]);
  expect(one.fragment.split('#define DO_SIDE_CHECK\n')).toHaveLength(2);
});

test('the engine writes a space after some names: the depth of the picture and that of the sun are one program all the same', () => {
  const space = (texts) => texts.map((t) => t.replace('#define MODE_RENDER_DEPTH\n', '#define MODE_RENDER_DEPTH \n'));
  const [picture, sun, plain] = [space(depth({ holes: 'discard;' })), space(depth({ holes: 'discard;', shadow: true })), depth({ holes: 'discard;' })].map((t) => join(...t));
  expect(picture.flags).toEqual({ k16_shadow: false });
  expect(sun.flags).toEqual({ k16_shadow: true });
  expect([picture.vertex, picture.fragment]).toEqual([sun.vertex, sun.fragment]);
  expect([picture.vertex, picture.fragment]).toEqual([plain.vertex, plain.fragment]);
});

test('a thing without light has one program, with and without a lamp near it', () => {
  const far = '#define DISABLE_LIGHT_DIRECTIONAL\n#define DISABLE_LIGHT_OMNI\n#define DISABLE_LIGHT_SPOT\n', near = far.replace('#define DISABLE_LIGHT_OMNI\n', '');
  const text = (lights, defines) => join(...depth({ defines }).map((t) => t.replace('#define DISABLE_FOG\n', `${lights}#define DISABLE_FOG\n`).replace('#define MODE_RENDER_DEPTH\n', '')));
  const [a, b] = [far, near].map((l) => text(l, ['MODE_UNSHADED']));
  expect([b.vertex, b.fragment]).toEqual([a.vertex, a.fragment]);
  expect(b.fragment.split('#define DISABLE_LIGHT_OMNI\n')).toHaveLength(2);
  // with light a lamp is another text
  expect(text(near, []).fragment).not.toBe(text(far, []).fragment);
});
