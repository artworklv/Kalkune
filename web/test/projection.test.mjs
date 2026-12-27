// The web renderer turns the picture upside down: PROJECTION_MATRIX[1][1] is negative there and positive on the desktop.
import { test, expect } from 'bun:test';
import { Glob } from 'bun';

test('a size in pixels does not depend on the sign of the projection', async () => {
  const bad = [];
  for await (const file of new Glob('**/*.{gdshader,gdshaderinc}').scan(new URL('../../game', import.meta.url).pathname))
    for (const line of (await Bun.file(new URL(`../../game/${file}`, import.meta.url)).text()).split('\n'))
      if (/(?<!abs\()PROJECTION_MATRIX\[1\]\[1\]/.test(line)) bad.push(`${file}: ${line.trim()}`);
  expect(bad).toEqual([]);
});
