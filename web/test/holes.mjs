// The same places for the old game (tools/old_holes.mjs) and for the tests: holes at walls and slabs of each house, points near
// them, craters on each ground of the site.
import { rng } from '../src/destruction/noise.js';

export const POINTS = 6000;
export const HOUSES = ['16', '18', '20', '14', 'WT', '22', 'G', 'KV'];

/** Holes of a house in its frame: at its walls and slabs. */
export function holesOf(plan, house, count = 24) {
  const r = rng(100 + house), out = [];
  const flat = plan.slabs.filter((s) => !s.frame);
  for (let i = 0; i < count; i++) {
    const big = i % 6 === 5 ? 4.5 : 1.5;
    if (i % 3 === 2 && flat.length) {
      const s = flat[Math.floor(r() * flat.length)];
      out.push([s.x0 + r() * (s.x1 - s.x0), s.yt + (r() - 0.5) * 0.6, s.z0 + r() * (s.z1 - s.z0), big]);
    } else {
      const w = plan.walls[Math.floor(r() * plan.walls.length)], u = r() * w.len;
      out.push([w.x0 + w.ux * u, w.yb + r() * (w.yt - w.yb), w.z0 + w.uz * u, big]);
    }
  }
  return out;
}
/** Points near the holes: [x, y, z, normal height of the face]. A third of them on the planes of the slabs. */
export function pointsOf(plan, holes, house) {
  const r = rng(900 + house), out = [];
  for (let i = 0; i < POINTS; i++) {
    const [x, y, z, R] = holes[i % holes.length], d = () => (r() - 0.5) * 2.4 * R;
    let py = y + d();
    if (i % 3 === 0 && plan.planes.length) py = plan.planes[Math.floor(r() * plan.planes.length)];
    out.push([x + d(), py, z + d(), [0, 1, -1, 0.3, 0.8][Math.floor(r() * 5)]]);
  }
  return out;
}
/** Holes on and round the balconies of house 16: lists that break some of them. */
export function balconyHoles(plan, seed) {
  const r = rng(5000 + seed), out = [];
  for (let i = 0; i < 6; i++) {
    const b = plan.balconies[Math.floor(r() * plan.balconies.length)];
    out.push([b.X0 + r() * (b.X1 - b.X0), b.Y + (r() - 0.6) * 1.2, (b.Z0 + b.Z1) / 2 + (r() - 0.5) * 1.4, r() < 0.2 ? 4.5 : 1.5]);
  }
  return out;
}
/** Craters on the site: [x, y above the ground, z, r]. */
export function cratersOf() {
  const r = rng(77), out = [[24, 0.05, -9, 1.5], [24.6, 0.05, -8.7, 1.5], [24, -0.3, -9, 4.5], [30, -0.4, -0.6, 4.5], [10, 0, 10.6, 1.5]];
  for (let i = 0; i < 25; i++) out.push([-90 + 270 * r(), (r() - 0.7) * 0.6, -85 + 240 * r(), i % 4 ? 1.5 : 4.5]);
  return out;
}
export function crateredPoints(list) {
  const r = rng(78), out = [];
  for (let i = 0; i < POINTS; i++) { const [x, , z, R] = list[i % list.length]; out.push([x + (r() - 0.5) * 5 * R, z + (r() - 0.5) * 5 * R]); }
  return out;
}
export const bits = (list) => { const b = new Uint8Array(Math.ceil(list.length / 8)); list.forEach((v, i) => { if (v) b[i >> 3] |= 1 << (i & 7); }); return Buffer.from(b).toString('base64'); };
export const unbits = (text, n) => { const b = Buffer.from(text, 'base64'); return Array.from({ length: n }, (_, i) => !!(b[i >> 3] & (1 << (i & 7)))); };
