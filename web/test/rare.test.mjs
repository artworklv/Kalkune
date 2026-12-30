import { expect, test } from 'bun:test';
import { mark, nameOf } from '../../tools/rare.mjs';
import RARE from '../../data/rare.json';

const WORLD = 'uniform SceneDataBlock {\n vec4 a; } b;\n', of = (flags, more = '') => ['void main() {}', `${flags.map((f) => `#define ${f}\n`).join('')}${WORLD}uniform sampler2D m_bark;\n${more}`, null];

test('the list knows a program after work on its shader, and marks no other pass of the same material', () => {
  const depth = of(['MODE_RENDER_DEPTH', 'RENDER_SHADOWS']), colour = of(['BASE_PASS']), list = [nameOf(depth)];
  const changed = of(['MODE_RENDER_DEPTH', 'RENDER_SHADOWS'], 'void light() { discard; }\n');
  expect(mark([changed, colour], list).map((p) => p[3])).toEqual([1, undefined]);
});

test('a program that writes into a buffer or draws no world is never rare: the page cannot wait for it', () => {
  const particles = [...of(['BASE_PASS']).slice(0, 2), [['out'], 35980]], canvas = ['void main() {}', 'uniform sampler2D m_bark;\n', null];
  expect(mark([particles, canvas], [particles, canvas].map(nameOf))).toEqual([particles, canvas]);
});

test('the list of the game holds no program that gives colours: the player waits for such a one in the middle of a drive', () => {
  expect(RARE.filter((name) => /\bBASE_PASS\b/.test(name))).toEqual([]);
});
