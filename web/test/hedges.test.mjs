// The wall of a hedge stands only where its bushes stand (hedges.js).
import { expect, test } from 'bun:test';
import { openHedges } from '../src/territory/hedges.js';

/** A wall of the generator: two sides, the ends and a top. */
function wall(ax, az, bx, bz, half, high, slope = 0) {
  const l = Math.hypot(bx - ax, bz - az), nx = -(bz - az) / l * half, nz = (bx - ax) / l * half, pos = [];
  for (const y of [-0.2, high]) for (const [x, z] of [[ax, az], [bx, bz]]) for (const s of [-1, 1]) pos.push(x + s * nx, y + slope * x, z + s * nz);
  const quad = (a, b, c, d) => [a, b, c, a, c, d];
  return { pos: Float32Array.from(pos), idx: Uint32Array.from([...quad(0, 2, 6, 4), ...quad(3, 1, 5, 7), ...quad(1, 0, 4, 5), ...quad(2, 3, 7, 6), ...quad(4, 6, 7, 5)]) };
}
/** True when a body at x is stopped by one of the triangles of the mesh (the walls lie along x). */
const shut = ({ pos, idx }, x) => {
  for (let t = 0; t < idx.length; t += 3) {
    const xs = [0, 1, 2].map((k) => pos[3 * idx[t + k]]);
    if (Math.min(...xs) <= x && Math.max(...xs) >= x) return true;
  }
  return false;
};
const bushes = (from, to) => Array.from({ length: Math.round(to - from) }, (_, k) => [8, from + k + 0.5, 0, 0.05, 0, 1]);

test('a hedge across a road is open on the road', () => {
  const m = wall(0, 0, 20, 0, 0.3, 1.2);
  const gone = openHedges(m, [...bushes(0, 8), ...bushes(13, 20)]);
  expect(gone).toBeGreaterThan(3);
  expect(gone).toBeLessThan(5);
  for (const x of [1, 4, 7.5, 13.5, 17, 19.5]) expect(shut(m, x)).toBe(true);
  for (const x of [9, 10.5, 12]) expect(shut(m, x)).toBe(false);
});

test('a full hedge and a wall without bushes stay', () => {
  for (const plants of [bushes(0, 20), [], [[8, 5, 0, 0, 0, 1]]]) {
    const m = wall(0, 0, 20, 0, 0.3, 1.2), idx = m.idx;
    expect(openHedges(m, plants)).toBe(0);
    expect(m.idx).toBe(idx);
  }
});

test('a hedge without one bush left goes, the box of a thing stays', () => {
  const hedge = wall(0, 0, 9, 0, 0.36, 1.12, 0.01), car = wall(0, 0, 4.5, 0, 0.9, 1.1, 0.01);
  expect(openHedges(hedge, [])).toBeCloseTo(9, 1);
  expect(hedge.idx.length).toBe(0);
  expect(openHedges(car, [])).toBe(0);
});
