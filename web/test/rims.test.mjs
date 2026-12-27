// The rim round the leaf of a door: no ray of a lamp goes through the gap between the leaf and the wall.
import { test, expect } from 'bun:test';
import { hemmed, rimOf } from '../src/site.js';
import { readTile } from '../src/territory/readTile.js';

test('the rim of a door covers the gap on each side and not the middle', () => {
  const { pos, idx } = rimOf({ box: [[0, 0, -0.02], [0.8, 2, 0.02]], quat: [0, Math.SQRT1_2, 0, Math.SQRT1_2], at: [10, 1, 5] }, [1, 0, 0], 0);      // the leaf goes from z 5 to 4.2 in the plane x = 10
  const covered = (y, z) => {
    for (let t = 0; t < idx.length; t += 3) {
      const [a, b, c] = [0, 1, 2].map((k) => [pos[3 * idx[t + k] + 1], pos[3 * idx[t + k] + 2]]);
      const side = (p, q) => (q[0] - p[0]) * (z - p[1]) - (q[1] - p[1]) * (y - p[0]), s = [side(a, b), side(b, c), side(c, a)];
      if (s.every((v) => v >= 0) || s.every((v) => v <= 0)) return true;
    }
    return false;
  };
  for (let k = 0; k <= 20; k++) for (const gap of [0.002, 0.012, 0.03]) {
    expect(covered(1 - gap, 5 - 0.04 * k)).toBe(true);
    expect(covered(3 + gap, 5 - 0.04 * k)).toBe(true);
    expect(covered(1 + 0.1 * k, 5 + gap)).toBe(true);
    expect(covered(1 + 0.1 * k, 4.2 - gap)).toBe(true);
  }
  expect(covered(2, 4.6)).toBe(false);
  for (let v = 0; v < pos.length; v += 3) expect(pos[v]).toBeCloseTo(10, 5);
});

test('a hem closes the step at the straight ends of a sheet, not at its waves', () => {
  const pos = [], idx = [], n = 10;
  for (let k = 0; k <= n; k++) for (const x of [0, 3]) pos.push(x, 0.02 * (k % 2), 0.015 * k);      // a sheet of 3 m with waves along z
  for (let k = 0; k < n; k++) { const a = 2 * k; idx.push(a, a + 1, a + 3, a, a + 3, a + 2); }
  const out = hemmed({ pos: Float32Array.from(pos), nor: new Float32Array(pos.length), idx: Uint32Array.from(idx) });
  const low = [];
  for (let v = 0; v < out.pos.length; v += 3) if (out.pos[v + 1] < -0.04) low.push(out.pos[v + 2].toFixed(2));
  expect(low.sort()).toEqual(['0.00', '0.00', '0.15', '0.15']);
  expect(out.idx.length - idx.length).toBe(2 * 12);
});

test('the high end of a sheet has a board from over its waves down to the inside, the low end none', () => {
  // waves along z, the sheet rises along x: z 0 to 0.6, x 0 to 4, y 0 to 0.4
  const pos = [], idx = [], rows = 9;
  for (let k = 0; k < rows; k++) for (const x of [0, 4]) pos.push(x, 0.1 * x + 0.025 * Math.sin(k * Math.PI / 2), 0.075 * k);
  for (let k = 0; k + 1 < rows; k++) { const v = 2 * k; idx.push(v, v + 1, v + 3, v, v + 3, v + 2); }
  const out = hemmed({ pos: Float32Array.from(pos), nor: new Float32Array(pos.length), idx: Uint32Array.from(idx) }), board = [...out.pos].slice(-12);
  expect(out.idx.length - idx.length).toBe(3 * 12);      // a hem at each side, one board
  expect(board.map((v) => +v.toFixed(3))).toEqual([4, 0.43, 0, 4, 0.43, 0.6, 4, 0.28, 0, 4, 0.28, 0.6]);
});

test('no board where the next sheet of the slope lies over the high end, one at the end of that sheet', () => {
  const pos = [], idx = [], rows = 9;
  for (const from of [0, 3.8]) for (let k = 0; k < rows; k++) {      // two sheets of 4 m with 0.2 m of overlap
    const v = pos.length / 3;
    for (const x of [from, from + 4]) pos.push(x, 0.1 * x + 0.025 * Math.sin(k * Math.PI / 2) + (from && 0.01), 0.075 * k);
    if (k + 1 < rows) idx.push(v, v + 1, v + 3, v, v + 3, v + 2);
  }
  const { pos: all } = hemmed({ pos: Float32Array.from(pos), nor: new Float32Array(pos.length), idx: Uint32Array.from(idx) }), boards = [];
  for (let v = pos.length; v < all.length; v += 12) if (all[v + 1] - all[v + 7] > 0.1) boards.push(+all[v].toFixed(2));
  expect(boards).toEqual([7.8]);
});

test('the roofs of the model stay whole: each number is finite and no board is over its roof', async () => {
  const { meshes } = await readTile(await Bun.file(new URL('../../models/k16.glb', import.meta.url)).arrayBuffer());
  const top = (a) => a.reduce((hi, y, i) => (i % 3 === 1 && y > hi ? y : hi), -Infinity);
  let boards = 0;
  for (const m of meshes) {
    if (!m.name?.startsWith('deco__') || !/^k16_gar_(slate|zinc|white|blue|maroon)/.test(m.material)) continue;
    const out = hemmed(m);
    expect(out.pos.every(Number.isFinite)).toBe(true);
    expect(top(out.pos) - top(m.pos)).toBeLessThan(0.1);
    boards += out.idx.length > m.idx.length;
  }
  expect(boards).toBeGreaterThan(5);
});
