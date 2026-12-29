// The ground of the yards follows its relief, also at a border of 100 m that has no vertex between its ends.
import { expect, test } from 'bun:test';
import { onRelief, reliefOf, yardCurbs } from '../src/yardGround.js';

const N = 121, hill = (x, z) => Math.round(300 * Math.sin(x / 9) + 20 * z);      // mm
const relief = reliefOf({ x0: 0, z0: -20, cell: 1, nx: N, nz: 41, h: Array.from({ length: N * 41 }, (_, i) => hill(i % N, Math.floor(i / N) - 20)) });
const p = (x, z) => [x, relief(x, z), z], up = (list) => list.flatMap(() => [0, 1, 0]);
const mesh = (tris) => { const c = tris.flat(); return { pos: Float32Array.from(c.flat()), nor: Float32Array.from(up(c)), uv: null, col: null, idx: Uint32Array.from(c, (_, i) => i) }; };
const facesOf = ({ pos, idx }) => Array.from({ length: idx.length / 3 }, (_, t) => [0, 1, 2].map((k) => [...pos.subarray(3 * idx[3 * t + k], 3 * idx[3 * t + k] + 3)]));
const area = ([a, b, c]) => ((b[0] - a[0]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[0] - a[0])) / 2;
// the fan of narrow triangles that a triangulation makes at a long border z = 0.25
const fan = (z, turn) => [[p(2, 0.25), p(110, 0.25), p(60, z)], ...Array.from({ length: 100 }, (_, i) => (i + 5 < 60 ? [p(2, 0.25), p(i + 6, z), p(i + 5, z)] : [p(110, 0.25), p(i + 6, z), p(i + 5, z)]))].map((t) => (turn ? t.toReversed() : t));

test('a long border lies on the relief on both sides, and nothing is missing', () => {
  const sides = [fan(1, false), fan(-1, true)].map(mesh), out = sides.map((m) => onRelief(m, relief));
  const edge = out.map((m) => new Set(facesOf(m).flat().filter(([, , z]) => z === 0.25).map(String)));
  expect([...edge[0]].sort()).toEqual([...edge[1]].sort());      // no gap
  for (const [i, m] of out.entries()) {
    const faces = facesOf(m), was = facesOf(sides[i]);
    for (const f of faces) {
      const [x, y, z] = [0, 1, 2].map((k) => (f[0][k] + f[1][k] + f[2][k]) / 3);
      expect(Math.abs(y - relief(x, z))).toBeLessThan(0.03);
      expect(Math.sign(area(f))).toBe(Math.sign(area(was[0])));
    }
    const sum = (list) => list.reduce((n, f) => n + area(f), 0);
    expect(sum(faces)).toBeCloseTo(sum(was), 2);
  }
});

test('short edges, other heights and places outside the relief stay as they are', () => {
  for (const tris of [[[p(1, 1), p(2, 1), p(2, 2)]], [[[1, 5, 1], [90, 5, 1], [90, 5, 3]]], [[[-90, 0, 1], [-10, 0, 1], [-10, 0, 3]]]]) { const m = mesh(tris); expect(onRelief(m, relief)).toBe(m); }
});

test('a person and a car climb the curb', () => {
  const flat = reliefOf({ x0: 0, z0: -20, cell: 1, nx: N, nz: 41, h: new Array(N * 41).fill(-960) }), [{ mesh: m }] = yardCurbs(flat).meshes;
  expect(Math.max(...m.pos.filter((_, i) => i % 3 === 1)) + 0.96).toBeLessThan(0.14);
});
