// The rows of the parts of a tile (`inst`) as buffers of MultiMesh, and the things of the streets (thingKinds.js) as numbers.
import { AJAR, CLASSES, frameOf, leavesOf, partOf, restOf, thingId } from './thingKinds.js';

const SEARCH = 8, SQUARE = 32, SURFACES = ['wood', 'metal', 'brick', 'concrete'];      // game/territory/things.gd
const CLASS = Object.keys(CLASSES), KIND = ['panel', 'post', 'gate', 'wicket', 'thing'];

/** The frame of a row as [columns x, y, z, origin] of Transform3D. */
const matrixOf = ({ c, n, X, Y, Z, rise }, x, y, z) => [[c * X, rise * X, -n * X], [0, Y, 0], [n * Z, 0, c * Z], [x, y, z]];
const turned = (a, [X, Y, Z, O], at) => {           // T(at) · R(a) · m
  const c = Math.cos(a), s = Math.sin(a), r = ([x, y, z]) => [c * x + s * z, y, c * z - s * x], o = r(O);
  return [r(X), r(Y), r(Z), [o[0] + at[0], o[1] + at[1], o[2] + at[2]]];
};
/** The buffer of a MultiMesh: 12 numbers for each row, 4 more for its colour. */
function bufferOf(rows, matrices, lamp) {
  const colored = lamp || rows.some((r) => r.length > 9), w = colored ? 16 : 12, out = new Float32Array(w * rows.length);
  matrices.forEach(([X, Y, Z, O], i) => {
    for (let k = 0; k < 3; k++) { out[w * i + 4 * k] = X[k]; out[w * i + 4 * k + 1] = Y[k]; out[w * i + 4 * k + 2] = Z[k]; out[w * i + 4 * k + 3] = O[k]; }
    if (colored) out.set(rows[i].length > 9 ? [rows[i][9], rows[i][10], rows[i][11], 1] : [1, 1, 1, 1], w * i + 12);
  });
  return { colored, out };
}
function boxOf(matrices) {
  const b = [Infinity, Infinity, Infinity, -Infinity, -Infinity, -Infinity];
  for (const [, , , o] of matrices) for (let k = 0; k < 3; k++) { b[k] = Math.min(b[k], o[k]); b[k + 3] = Math.max(b[k + 3], o[k]); }
  return b;
}

/**
 * @param {[object, object][]} lists   [inst, brk]: part -> rows (thingKinds.js `frameOf`)
 * @returns {{ entries: object[], numbers: Map<string, number> }} `numbers`: `<list>|<part>` -> its entry; the leaves of a gate
 *   are the entries `<part>#0`, `<part>#1`
 */
export function packInstances(pack, lists) {
  const entries = [], numbers = new Map();
  const put = (part, rows, matrices) => {
    const { colored, out } = bufferOf(rows, matrices, /^(lamp_|pole|old_pole|signal|tl_)/.test(part));      // the alpha of a lamp that lies goes to 0: no light
    entries.push({ part, n: rows.length, colored, rows: pack.add(out), box: boxOf(matrices) });
  };
  for (const [at, [inst, brk]] of lists.entries()) {
    for (const [name, rows] of Object.entries(inst ?? {})) {
      if (!rows.length) continue;
      const part = partOf(name, brk);
      numbers.set(`${at}|${name}`, entries.length);
      if (part?.kind !== 'gate' && part?.kind !== 'wicket') { put(name, rows, rows.map((r) => matrixOf(frameOf(r), r[0], r[1], r[2]))); continue; }
      const rest = restOf(part.kind), more = part.kind === 'wicket' ? -AJAR : 0;
      leavesOf(part).forEach((leaf, k) => {
        put(`${name}#${k}`, rows, rows.map((r) => {
          const { at: hinge, yaw, rel } = leafOf(r, leaf, more);
          return turned(yaw + rest * leaf.open, rel, hinge);
        }));
      });
    }
  }
  return { entries, numbers };
}

/** A leaf of a gate at its row: the hinge in the game, its yaw when closed, the part in the frame of the hinge. */
function leafOf(row, leaf, more) {
  const closed = frameOf(row, more), shape = frameOf([0, 0, 0, 0, ...row.slice(4)]), h = shape.at(leaf.hinge, 0, 0);
  const rel = matrixOf(shape, -h[0], -h[1], -h[2]);
  const box = [Infinity, Infinity, Infinity, -Infinity, -Infinity, -Infinity], [x0, y0, z0, x1, y1, z1] = leaf.box;
  for (const x of [x0, x1]) for (const y of [y0, y1]) for (const z of [z0, z1]) {
    const p = shape.at(x, y, z);
    for (let k = 0; k < 3; k++) { box[k] = Math.min(box[k], p[k] - h[k]); box[k + 3] = Math.max(box[k + 3], p[k] - h[k]); }
  }
  return { at: closed.at(leaf.hinge, 0, 0), yaw: row[3] + more, rel, box };
}

/** A box of 8 corners as its middle, half size, quaternion. */
function solidOf(k) {
  const p = (i) => [k[3 * i], k[3 * i + 1], k[3 * i + 2]], sub = (a, b) => a.map((v, i) => v - b[i]), o = p(0), x = sub(p(1), o), y = sub(p(4), o), z = sub(p(3), o);
  const len = (v) => Math.hypot(...v), lx = len(x) || 1, lz = len(z) || 1, X = x.map((v) => v / lx), Z = z.map((v) => v / lz);
  const Y = [Z[1] * X[2] - Z[2] * X[1], Z[2] * X[0] - Z[0] * X[2], Z[0] * X[1] - Z[1] * X[0]];
  const c = o.map((v, i) => v + (x[i] + y[i] + z[i]) / 2);
  // the quaternion of the basis (X, Y, Z)
  const t = X[0] + Y[1] + Z[2];
  let q;
  if (t > 0) { const s = 0.5 / Math.sqrt(t + 1); q = [(Y[2] - Z[1]) * s, (Z[0] - X[2]) * s, (X[1] - Y[0]) * s, 0.25 / s]; }
  else if (X[0] > Y[1] && X[0] > Z[2]) { const s = 2 * Math.sqrt(1 + X[0] - Y[1] - Z[2]); q = [0.25 * s, (Y[0] + X[1]) / s, (Z[0] + X[2]) / s, (Y[2] - Z[1]) / s]; }
  else if (Y[1] > Z[2]) { const s = 2 * Math.sqrt(1 + Y[1] - X[0] - Z[2]); q = [(Y[0] + X[1]) / s, 0.25 * s, (Z[1] + Y[2]) / s, (Z[0] - X[2]) / s]; }
  else { const s = 2 * Math.sqrt(1 + Z[2] - X[0] - Y[1]); q = [(Z[0] + X[2]) / s, (Z[1] + Y[2]) / s, 0.25 * s, (X[1] - Y[0]) / s]; }
  return [...c, lx / 2, len(y) / 2, lz / 2, ...q];
}

/**
 * The things of a tile as runs (territory/things.gd): `ids`; `things` [class, kind, x, y, z, yaw, height, reach, first piece, pieces, first box, boxes,
 * first leaf, leaves]; `pieces` [entry, row]; `solids` [middle, half size, quaternion]; `leaves` [entry, row, hinge, yaw, open angle, box, the 4
 * columns of the part in the frame of the hinge]; `spans` [thing, thing] of the wires. `start`, `of`: the things that touch each square of 8 m;
 * `squares` [x, z (the middle of a square of 32 m), surface, bullets fly through, first, count] in `order`: one body each.
 */
export function packThings(pack, things, lists, numbers, spans, tile) {
  things.sort((a, b) => a.id - b.id);      // the game finds a number by halves
  const rows = [], pieces = [], solids = [], leaves = [];
  for (const t of things) {
    const row = [CLASS.indexOf(t.c), KIND.indexOf(t.kind), t.x, t.y, t.z, t.yaw, t.h, t.r, pieces.length / 2, 0, solids.length / 10, 0, leaves.length / 25, 0];
    for (const [name, i, list] of t.parts) {
      const [inst, brk] = lists[list], entry = numbers.get(`${list}|${name}`);
      if (!t.gate) { pieces.push(entry, i); row[9]++; continue; }
      const part = partOf(name, brk);
      leavesOf(part).forEach((leaf, k) => {
        const l = leafOf(inst[name][i], leaf, part.kind === 'wicket' ? -AJAR : 0);
        leaves.push(entry + k, i, ...l.at, l.yaw, leaf.open, ...l.box, ...l.rel.flat());
        row[13]++;
      });
    }
    for (const b of t.boxes) { solids.push(...solidOf(b)); row[11]++; }
    rows.push(...row);
  }
  const N = Math.ceil(tile.size / SEARCH), cells = Array.from({ length: N * N }, () => []), squares = new Map(), col = (v) => Math.min(N - 1, Math.max(0, Math.floor(v / SEARCH)));
  things.forEach((t, n) => {
    for (let i = col(t.x - t.r - tile.x0); i <= col(t.x + t.r - tile.x0); i++) for (let k = col(t.z - t.r - tile.z0); k <= col(t.z + t.r - tile.z0); k++) cells[i * N + k].push(n);
    const c = CLASSES[t.c], x = (Math.floor(t.x / SQUARE) + 0.5) * SQUARE, z = (Math.floor(t.z / SQUARE) + 0.5) * SQUARE, key = `${x}|${z}|${c.surface}|${!!c.thru}`;
    if (!squares.has(key)) squares.set(key, { x, z, surface: SURFACES.indexOf(c.surface), thru: +!!c.thru, of: [] });
    squares.get(key).of.push(n);
  });
  const start = new Int32Array(N * N + 1), order = [], table = [];
  cells.forEach((c, i) => { start[i + 1] = start[i] + c.length; });
  for (const q of squares.values()) { table.push(q.x, q.z, q.surface, q.thru, order.length, q.of.length); order.push(...q.of); }
  return {
    across: N, start: pack.add(start), of: pack.add(Int32Array.from(cells.flat())), order: pack.add(Int32Array.from(order)), squares: pack.add(Float32Array.from(table)),
    count: things.length, ids: pack.add(Float64Array.from(things, (t) => t.id)), things: pack.add(Float32Array.from(rows)), pieces: pack.add(Int32Array.from(pieces)),
    solids: pack.add(Float32Array.from(solids)), leaves: pack.add(Float32Array.from(leaves)), spans: pack.add(Float64Array.from(spans.flatMap(([ax, az, bx, bz]) => [thingId(ax, az), thingId(bx, bz)]))),
  };
}

/** The normals of thin wires, from their axis to each corner of the cross-section: town.gdshaderinc makes a wire wider along them.
 *  The faces in the files (detail_things.py `_wires`) look inwards. */
export function wireNormals({ pos, idx }) {
  const at = new Map(), out = new Float32Array(pos.length), key = (v) => `${Math.round(pos[3 * v] * 1000)},${Math.round(pos[3 * v + 1] * 1000)},${Math.round(pos[3 * v + 2] * 1000)}`;
  for (let t = 0; t < idx.length; t += 3) {
    const [a, b, c] = [0, 1, 2].map((k) => 3 * idx[t + k]), u = [0, 1, 2].map((k) => pos[b + k] - pos[a + k]), w = [0, 1, 2].map((k) => pos[c + k] - pos[a + k]);
    const n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]];
    const l = Math.hypot(...n) || 1;
    for (let i = 0; i < 3; i++) n[i] /= l;
    for (let k = 0; k < 3; k++) {      // each face round a corner once: some have one triangle there, some two
      const q = key(idx[t + k]), faces = at.get(q) ?? at.set(q, []).get(q);
      if (!faces.some((m) => m[0] * n[0] + m[1] * n[1] + m[2] * n[2] > 0.95)) faces.push(n);
    }
  }
  for (let v = 0; v < pos.length / 3; v++) {
    const n = (at.get(key(v)) ?? []).reduce((s, m) => s.map((x, i) => x + m[i]), [0, 0, 0]), l = Math.hypot(...n) || 1;
    for (let i = 0; i < 3; i++) out[3 * v + i] = -n[i] / l;
  }
  return out;
}

/** The number + 1 of the span of each vertex of the wires (0 = none): the wires go with the first of its 2 posts that falls. */
export function spanOf(m, spans) {
  const { pos, idx } = m, out = new Float32Array(pos.length / 3);
  for (let t = 0; t < idx.length; t += 3) {
    let x = 0, z = 0, best = 0.6, s = 0;
    for (let k = 0; k < 3; k++) { x += pos[3 * idx[t + k]] / 3; z += pos[3 * idx[t + k] + 2] / 3; }
    spans.forEach(([ax, az, bx, bz], i) => {
      const dx = bx - ax, dz = bz - az, l2 = dx * dx + dz * dz, u = ((x - ax) * dx + (z - az) * dz) / l2;
      if (u < -0.02 || u > 1.02) return;
      const d = Math.abs((x - ax) * dz - (z - az) * dx) / Math.sqrt(l2);
      if (d < best) { best = d; s = i + 1; }
    });
    for (let k = 0; k < 3; k++) out[idx[t + k]] = s;
  }
  return out;
}
