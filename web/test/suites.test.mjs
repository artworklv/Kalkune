import { expect, test } from 'bun:test';
import { parts, suites } from '../../tools/suites.mjs';

test('each suite of the game runs in exactly one part of the check', () => {
  const all = suites();
  expect(all.length).toBeGreaterThan(50);
  for (const n of [1, 3, 4]) {
    const p = parts(all, n);
    expect(p.flat().sort()).toEqual([...all].sort());
    expect(p.every((x) => x.length > 0)).toBe(true);
  }
});
