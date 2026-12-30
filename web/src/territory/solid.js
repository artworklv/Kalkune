// The collision of a tile for Jolt: the triangles in squares of 32 m, one body for each square, surface class and kind of
// ground (docs/modules.md): a square is built in one frame, a crater changes only its own.
import { CLASSES, surfaceOf } from '../surfaces.js';
import { groundOf } from '../destruction/ground.js';

const CELL = 32, KEEP_BIT = 1 << 19;
const BODY = 9 * 1500;      // numbers: Jolt sorts the triangles of a body in one go, 10,000 of them are 40 ms of a frame

/** Jolt refuses a triangle that is less than 1 mm high; `a`, `b`, `c` = the places of its corners in `pos`. */
export function thin(pos, a, b, c) {
  const ux = pos[b] - pos[a], uy = pos[b + 1] - pos[a + 1], uz = pos[b + 2] - pos[a + 2], vx = pos[c] - pos[a], vy = pos[c + 1] - pos[a + 1], vz = pos[c + 2] - pos[a + 2];
  const wide = Math.max(Math.hypot(ux, uy, uz), Math.hypot(vx, vy, vz), Math.hypot(ux - vx, uy - vy, uz - vz));
  return Math.hypot(uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx) < Math.max(wide, 0.01) * 1e-3;
}

/** The triangles in groups of neighbours of at most BODY numbers. */
function halves(faces) {
  if (faces.length <= BODY) return [faces];
  const lo = [Infinity, Infinity, Infinity], hi = [-Infinity, -Infinity, -Infinity];
  for (let k = 0; k < faces.length; k++) { lo[k % 3] = Math.min(lo[k % 3], faces[k]); hi[k % 3] = Math.max(hi[k % 3], faces[k]); }
  const size = hi.map((v, k) => v - lo[k]), axis = size.indexOf(Math.max(...size)), n = faces.length / 9;
  const middle = Float32Array.from({ length: n }, (_, t) => faces[9 * t + axis] + faces[9 * t + 3 + axis] + faces[9 * t + 6 + axis]);
  const order = Uint32Array.from({ length: n }, (_, t) => t).sort((a, b) => middle[a] - middle[b]), half = n >> 1;
  return [order.subarray(0, half), order.subarray(half)].flatMap((part) => {
    const out = new Float32Array(9 * part.length);
    part.forEach((t, i) => out.set(faces.subarray(9 * t, 9 * t + 9), 9 * i));
    return halves(out);
  });
}

/** The lowest and the highest corner of the triangles: [x, y, z, x, y, z]. */
function boxOf(faces) {
  const box = [Infinity, Infinity, Infinity, -Infinity, -Infinity, -Infinity];
  for (let k = 0; k < faces.length; k++) { const a = k % 3, v = faces[k]; if (v < box[a]) box[a] = v; if (v > box[a + 3]) box[a + 3] = v; }
  return box;
}

/** @returns {object[]} { x, z (the middle), surface, ground, shore, cut, faces }; with `cut` also `box`: the game looks there for the bodies that a hole meets */
export function solids(pack, meshes, tile) {
  const n = Math.max(1, Math.round(tile.size / CELL)), cells = new Map();
  const col = (v) => Math.min(n - 1, Math.max(0, Math.floor(v)));
  for (const m of meshes) {
    if (!/^(solid|col|glass)__/.test(m.name) || m.material === 'k16_dt_glass' || m.thing) continue;      // panes and things have boxes of their own
    const surface = CLASSES.indexOf(surfaceOf(m.material)), ground = /^(solid)__/.test(m.name) ? groundOf(m.material) ?? -1 : -1, shore = m.material === 'k16_town_shore';
    const house = !!m.fid1 && /^k16_dt_(ex|in)_/.test(m.material), { pos, idx } = m;
    for (let t = 0; t < idx.length; t += 3) {
      const a = 3 * idx[t], b = 3 * idx[t + 1], c = 3 * idx[t + 2];
      if (thin(pos, a, b, c)) continue;
      const i = col(((pos[a] + pos[b] + pos[c]) / 3 - tile.x0) / CELL), k = col(((pos[a + 2] + pos[b + 2] + pos[c + 2]) / 3 - tile.z0) / CELL);
      const cut = house && m.fid1[idx[t]] < KEEP_BIT, key = `${i}|${k}|${surface}|${ground}|${shore}|${cut}`;
      let cell = cells.get(key);
      if (!cell) cells.set(key, cell = { x: tile.x0 + (i + 0.5) * CELL, z: tile.z0 + (k + 0.5) * CELL, surface, ground, shore, cut, list: [] });
      cell.list.push(pos[a], pos[a + 1], pos[a + 2], pos[b], pos[b + 1], pos[b + 2], pos[c], pos[c + 1], pos[c + 2]);
    }
  }
  return [...cells.values()].flatMap(({ list, ...cell }) => halves(Float32Array.from(list)).map((faces) => ({ ...cell, ...(cell.cut && { box: boxOf(faces) }), faces: pack.add(faces) })));
}
