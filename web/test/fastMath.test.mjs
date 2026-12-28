import { expect, test } from 'bun:test';
import { Glob } from 'bun';
import { slowMath } from '../../tools/fastMath.mjs';

const ROOT = new URL('../../', import.meta.url).pathname;

test('no shader of the game asks isnan() or isinf(): Chrome on a Mac makes such a program slow', async () => {
  const bad = [];
  let shaders = 0;
  for (const dir of ['game', 'web/src']) for await (const file of new Glob('**/*.{gdshader,gdshaderinc,gd,js}').scan(ROOT + dir)) {
    if (/^(\.godot|node_modules)\//.test(file)) continue;
    shaders += /\.gdshader/.test(file) ? 1 : 0;
    if (slowMath(await Bun.file(`${ROOT}${dir}/${file}`).text())) bad.push(`${dir}/${file}`);
  }
  expect(shaders).toBeGreaterThan(40);
  expect(bad).toEqual([]);
});

test('a call counts, a comment and the functions of the scripts do not', () => {
  expect(slowMath('bool a = any( isnan (c));')).toBe(true);
  expect(slowMath('x = isinf(y);')).toBe(true);
  expect(slowMath('// not isnan(): slow\n/* isinf(x) */ if (is_nan(x) || Number.isNaN(x)) {}')).toBe(false);
});
