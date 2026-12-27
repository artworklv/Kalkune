// The walls of the hedges. The generator (detail_yard.py `_hedge` of the old game) plants no bush on a road or in a door way, but its
// wall for the player goes on there: an invisible wall across the road. Here a wall stands only where bushes stand.

const STEP = 0.25, REACH = 0.75, SIDE = 0.35;      // m: a sample of the wall; a bush holds this much along the wall, and stands this near to it
const CELL = 2;

/** The walls [a, b, half width, [low a, high a, low b, high b]] of a collision mesh, with their triangles. */
function wallsOf({ pos, idx }) {
  const number = new Map(), of = new Int32Array(pos.length / 3), up = [];
  for (let v = 0; v < of.length; v++) {
    const key = `${Math.round(pos[3 * v] * 500)},${Math.round(pos[3 * v + 1] * 500)},${Math.round(pos[3 * v + 2] * 500)}`;
    if (!number.has(key)) { number.set(key, up.length); up.push(up.length); }
    of[v] = number.get(key);
  }
  const root = (i) => { while (up[i] !== i) i = up[i] = up[up[i]]; return i; };
  for (let t = 0; t < idx.length; t += 3) { const a = root(of[idx[t]]); up[root(of[idx[t + 1]])] = a; up[root(of[idx[t + 2]])] = a; }
  const parts = new Map();
  for (let t = 0; t < idx.length; t += 3) { const r = root(of[idx[t]]); if (!parts.has(r)) parts.set(r, []); parts.get(r).push(t); }
  const out = [];
  for (const tris of parts.values()) {
    if (tris.length < 6 || tris.length > 10) continue;      // two sides, a top and mostly the ends
    const columns = [];
    for (const t of tris) for (let k = 0; k < 3; k++) {
      const v = 3 * idx[t + k], x = pos[v], y = pos[v + 1], z = pos[v + 2];
      let c = columns.find((q) => Math.hypot(q.x - x, q.z - z) < 0.02);
      if (!c) columns.push(c = { x, z, low: y, high: y });
      c.low = Math.min(c.low, y);
      c.high = Math.max(c.high, y);
    }
    if (columns.length !== 4) continue;
    const [first, ...rest] = columns, far = rest.map((c) => [Math.hypot(c.x - first.x, c.z - first.z), c]).sort((p, q) => p[0] - q[0]);
    const near = far[0][1], other = far.slice(1).map(([, c]) => c), mid = (p, q) => [(p.x + q.x) / 2, (p.z + q.z) / 2];
    if (far[0][0] > 2.2 || far[1][0] < Math.max(0.5, 1.2 * far[0][0])) continue;
    out.push({ tris, a: mid(first, near), b: mid(...other), half: far[0][0] / 2, y: [first.low, first.high, other[0].low, other[0].high] });
  }
  return out;
}

/** Takes the parts without a bush out of the hedge walls of `mesh`, in place. `plants` = rows [kind, x, y, z, ...]. Returns the length that went (m). */
export function openHedges(mesh, plants) {
  const cells = new Map(), key = (i, k) => i * 100003 + k;
  for (const [, x, , z] of plants) {
    const c = key(Math.floor(x / CELL), Math.floor(z / CELL));
    if (!cells.has(c)) cells.set(c, []);
    cells.get(c).push([x, z]);
  }
  const gone = new Set(), pos = [], idx = [];
  let open = 0;
  for (const { tris, a, b, half, y } of wallsOf(mesh)) {
    const length = Math.hypot(b[0] - a[0], b[1] - a[1]), u = [(b[0] - a[0]) / length, (b[1] - a[1]) / length], along = [], seen = new Set();
    for (let s = 0; s <= length + CELL; s += CELL) {
      const i = Math.floor((a[0] + u[0] * s) / CELL), k = Math.floor((a[1] + u[1] * s) / CELL);
      for (let di = -1; di <= 1; di++) for (let dk = -1; dk <= 1; dk++) {
        const c = key(i + di, k + dk);
        if (seen.has(c)) continue;
        seen.add(c);
        for (const [x, z] of cells.get(c) ?? []) {
          const s1 = (x - a[0]) * u[0] + (z - a[1]) * u[1], w = (z - a[1]) * u[0] - (x - a[0]) * u[1];
          if (Math.abs(w) < SIDE && s1 > -REACH && s1 < length + REACH) along.push(s1);
        }
      }
    }
    // a long thick wall with the slope of the ground is a hedge too when the road took all its bushes; the boxes of things are level or short
    const bare = Math.abs(y[0] - y[2]) > 0.005 && half > 0.14 && length > 11 * half && y[1] - y[0] > 1.1 && y[1] - y[0] < 4;
    if (!bare && along.length < Math.max(2, length * 0.3)) continue;
    const n = Math.ceil(length / STEP), runs = [];
    for (let i = 0; i < n; i++) {
      const s = (i + 0.5) * length / n;
      if (!along.some((p) => Math.abs(p - s) < REACH)) continue;
      if (runs.at(-1)?.[1] === i) runs.at(-1)[1] = i + 1; else runs.push([i, i + 1]);
    }
    if (runs.length === 1 && runs[0][0] === 0 && runs[0][1] === n) continue;
    for (const t of tris) gone.add(t);
    open += length;
    for (const [i0, i1] of runs) {
      const first = pos.length / 3;
      open -= (i1 - i0) * length / n;
      for (const i of [i0, i1]) {
        const f = i / n;
        for (const side of [-half, half]) for (const [p, q] of [[0, 2], [1, 3]]) pos.push(a[0] + (b[0] - a[0]) * f - u[1] * side, y[p] + (y[q] - y[p]) * f, a[1] + (b[1] - a[1]) * f + u[0] * side);
      }
      for (const [p, q, r, s] of [[0, 1, 5, 4], [2, 3, 7, 6], [1, 3, 7, 5], [0, 1, 3, 2], [4, 5, 7, 6]]) idx.push(first + p, first + q, first + r, first + p, first + r, first + s);
    }
  }
  if (!gone.size) return 0;
  const old = mesh.pos.length / 3, kept = [];
  for (let t = 0; t < mesh.idx.length; t += 3) if (!gone.has(t)) kept.push(mesh.idx[t], mesh.idx[t + 1], mesh.idx[t + 2]);
  const all = new Float32Array(mesh.pos.length + pos.length);
  all.set(mesh.pos);
  all.set(pos, mesh.pos.length);
  mesh.pos = all;
  mesh.idx = Uint32Array.from([...kept, ...idx.map((i) => i + old)]);
  return open;
}
