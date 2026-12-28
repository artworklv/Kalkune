// The leaf of a door in pieces (destruction/leaf.js).
import { expect, test } from 'bun:test';
import { blowsOf } from '../src/doorKinds.js';
import { breakLeaf, cells, HOLE, LOCK, SHARDS } from '../src/destruction/leaf.js';

/** A box with the size of a leaf, as a mesh of the model. */
function box(name, [a0, y0, d0], [a1, y1, d1]) {
  const pos = [], nor = [], uv = [], idx = [];
  for (const [axis, at, s] of [[0, a0, -1], [0, a1, 1], [1, y0, -1], [1, y1, 1], [2, d0, -1], [2, d1, 1]]) {
    const [u, v] = [(axis + 1) % 3, (axis + 2) % 3], lo = [a0, y0, d0], hi = [a1, y1, d1], first = pos.length / 3;
    for (const [p, q] of s > 0 ? [[0, 0], [1, 0], [1, 1], [0, 1]] : [[0, 0], [0, 1], [1, 1], [1, 0]]) {
      const c = [0, 0, 0], n = [0, 0, 0];
      c[axis] = at; c[u] = p ? hi[u] : lo[u]; c[v] = q ? hi[v] : lo[v]; n[axis] = s;
      pos.push(...c); nor.push(...n); uv.push(p, q);
    }
    idx.push(first, first + 1, first + 2, first, first + 2, first + 3);
  }
  return { name, pos, nor, uv, idx };
}
const leaf = () => [box('paint', [0, 0, -0.02], [0.88, 2, 0.02]), box('handle', [0.8, 1, 0.02], [0.84, 1.03, 0.07])];
const each = (m, fn) => { for (let t = 0; t < m.idx.length; t += 3) fn([0, 1, 2].map((k) => m.pos.slice(3 * m.idx[t + k], 3 * m.idx[t + k] + 3)), m.piece[m.idx[t]], m.nor.slice(3 * m.idx[t], 3 * m.idx[t] + 3)); };
const area = (p, q, r) => Math.abs((q[0] - p[0]) * (r[1] - p[1]) - (r[0] - p[0]) * (q[1] - p[1])) / 2;

test('the pieces of a wooden leaf are the whole leaf, and the shards are the hole', () => {
  for (let seed = 0; seed < 40; seed++) {
    const paint = breakLeaf(leaf(), { w: 0.88, h: 2, how: 'wood', seed }).find((m) => m.name === 'paint'), front = Array(9).fill(0);
    let lo = [9, 9], hi = [-9, -9];
    each(paint, (tri, piece, n) => {
      if (n[2] < 0.9) return;
      front[piece] += area(...tri);
      if (piece >= SHARDS) for (const p of tri) { lo = lo.map((v, k) => Math.min(v, p[k])); hi = hi.map((v, k) => Math.max(v, p[k])); }
    });
    expect(front.reduce((a, b) => a + b)).toBeCloseTo(0.88 * 2, 4);
    expect(front.every((v) => v > 0.004)).toBe(true);
    // an arm goes through, a body does not
    expect([hi[0] - lo[0], hi[1] - lo[1]].map((v, k) => Math.abs(v - [HOLE.w, HOLE.h][k]) < 0.05)).toEqual([true, true]);
    expect(Math.abs((hi[1] + lo[1]) / 2 - HOLE.y)).toBeLessThan(0.04);
  }
});

test('the torn faces look out of their piece, and the splinters stay in the leaf', () => {
  const raw = breakLeaf(leaf(), { w: 0.88, h: 2, how: 'wood', seed: 3 }).find((m) => m.name === 'raw'), { list } = cells(0.88, 2, 3);
  let cuts = 0;
  each(raw, (tri, piece, n) => {
    const [p, q, r] = tri, u = q.map((v, i) => v - p[i]), v = r.map((w, i) => w - p[i]), c = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    expect(c[0] * n[0] + c[1] * n[1] + c[2] * n[2]).toBeGreaterThan(0);
    for (const [, , d] of tri) expect(Math.abs(d)).toBeLessThan(0.0201);
    if (n[2] !== 0 || Math.abs(n[0]) === 1 || Math.abs(n[1]) === 1) return;
    cuts++;
    const mid = [0, 1].map((k) => (tri[0][k] + tri[1][k] + tri[2][k]) / 3 + n[k] * 0.003);
    expect(list[piece].some(([x, y, l]) => x * mid[0] + y * mid[1] > l)).toBe(true);
  });
  expect(cuts).toBeGreaterThan(30);
});

test('a steel leaf bends away from the blows and has no hole; its lock is a piece', () => {
  const bent = breakLeaf(leaf(), { w: 0.88, h: 2, how: 'steel', seed: 5, dents: 4, side: 1 }), paint = bent.find((m) => m.name === 'paint');
  const d = paint.pos.filter((_, i) => i % 3 === 2);
  expect(Math.max(...d)).toBeGreaterThan(0.05);
  expect(Math.min(...d)).toBeGreaterThan(-0.021);
  let front = 0;
  each(paint, (tri, piece, n) => { expect(piece).toBe(0); if (n[2] > 0.5) front += area(...tri); });
  expect(front).toBeCloseTo(0.88 * 2, 3);
  expect(new Set(bent.find((m) => m.name === 'handle').piece)).toEqual(new Set([LOCK]));
  expect(bent.some((m) => m.name === 'raw')).toBe(false);
});

test('how many blows a door stands', () => {
  expect([['door', false], ['apt_door', false], ['entrance', false], ['entrance', true], ['garage', true], ['hatch', false], ['gate', false]].map((a) => blowsOf(...a))).toEqual([4, 5, 6, 7, 7, 0, 7]);
});
