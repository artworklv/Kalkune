// The ground of the yards on its relief. The model has long borders of asphalt without a vertex between their ends (one of 138 m along
// the drive of house 16): the triangles there followed the straight line between the ends and not the relief, up to 0.5 m over or under it. That
// was a wall, a ditch and a step along the drive. Each vertex of the old ground lies on the grid `ground` of k16_meta.json, which
// the server has too: a long edge gets more vertices on this grid.
import { IDENTITY, matrixOf, multiply, place } from './readFlat.js';
import { CURB } from './destruction/ground.js';

const LONG = 1.5, ON = 0.01;      // m: the diagonal of a cell is shorter; a vertex this near is on the relief
const WIDTH = { pos: 3, nor: 3, uv: 2, col: 4 };

/** The height of the relief (`ground` of k16_meta.json) at a place, NaN outside. */
export function reliefOf({ x0, z0, cell, nx, nz, h }) {
  return (x, z) => {
    const fx = (x - x0) / cell, fz = (z - z0) / cell;
    if (!(fx >= 0 && fz >= 0 && fx <= nx - 1 && fz <= nz - 1)) return NaN;
    const i = Math.min(nx - 2, Math.floor(fx)), k = Math.min(nz - 2, Math.floor(fz)), u = fx - i, v = fz - k, o = k * nx + i;
    return ((h[o] * (1 - u) + h[o + 1] * u) * (1 - v) + (h[o + nx] * (1 - u) + h[o + nx + 1] * u) * v) / 1000;
  };
}

/**
 * How many parts an edge gets. The edge alone says it: the two triangles at it do the same, so there is no gap. Also a level edge
 * is divided: with a long side in a narrow triangle the cuts across it would be long.
 */
function partsOf(relief, [ax, ay, az], [bx, by, bz]) {
  const long = Math.hypot(bx - ax, bz - az);
  return long > LONG && Math.abs(ay - relief(ax, az)) < ON && Math.abs(by - relief(bx, bz)) < ON ? Math.ceil(long / LONG) : 1;
}

/**
 * A triangle with more vertices on its sides as triangles: always the ear with the shortest cut, so a narrow one becomes a row of short pieces.
 * `on` = the sides (bits) that a vertex is on: vertices on one side make no triangle.
 */
function clip(ring, out) {
  while (ring.length > 3) {
    let best = -1, least = Infinity;
    for (let i = 0, n = ring.length; i < n; i++) {
      const p = ring[(i + n - 1) % n], q = ring[i], r = ring[(i + 1) % n], d = (p.at[0] - r.at[0]) ** 2 + (p.at[2] - r.at[2]) ** 2;
      if (d < least && !(p.on & q.on & r.on) && !ring.reduce((on, x) => (x === q ? on : on & x.on), 7)) { best = i; least = d; }
    }
    const n = ring.length;
    out.push(ring[(best + n - 1) % n].v, ring[best].v, ring[(best + 1) % n].v);
    ring.splice(best, 1);
  }
  out.push(ring[0].v, ring[1].v, ring[2].v);
}

/** A mesh in game axes ({ pos, nor, uv, col, idx }) with its long edges on the relief; the same object when there is nothing to do. */
export function onRelief(mesh, relief) {
  const kinds = Object.keys(WIDTH).filter((k) => mesh[k]), n = mesh.pos.length / 3, width = Object.fromEntries(kinds.map((k) => [k, mesh[k].length / n]));
  const more = Object.fromEntries(kinds.map((k) => [k, []])), sides = new Map(), idx = [];
  let count = n;
  const get = (k, v, c) => (v < n ? mesh[k][width[k] * v + c] : more[k][width[k] * (v - n) + c]), at = (v) => [get('pos', v, 0), get('pos', v, 1), get('pos', v, 2)];
  const between = (a, b) => {      // the new vertices from a to b
    const p = at(a), q = at(b), parts = partsOf(relief, p, q), first = count;
    for (let s = 1; s < parts; s++) {
      const u = s / parts, x = p[0] + (q[0] - p[0]) * u, z = p[2] + (q[2] - p[2]) * u, o = 3 * (count++ - n);
      for (const k of kinds) for (let c = 0; c < width[k]; c++) more[k].push(get(k, a, c) + (get(k, b, c) - get(k, a, c)) * u);
      more.pos[o + 1] = relief(x, z);
      if (more.nor) {
        const d = 0.5, nx = relief(x - d, z) - relief(x + d, z) || 0, nz = relief(x, z - d) - relief(x, z + d) || 0, l = Math.hypot(nx, 1, nz);
        more.nor.splice(o, 3, nx / l, 1 / l, nz / l);
      }
    }
    return Array.from({ length: parts - 1 }, (_, s) => first + s);
  };
  const side = (a, b) => {
    const key = a < b ? a * 1e8 + b : b * 1e8 + a;
    if (!sides.has(key)) sides.set(key, a < b ? between(a, b) : between(b, a));
    return a < b ? sides.get(key) : sides.get(key).toReversed();
  };
  for (let t = 0; t < mesh.idx.length; t += 3) {
    const c = [mesh.idx[t], mesh.idx[t + 1], mesh.idx[t + 2]], ring = [0, 1, 2].flatMap((k) => [[c[k], (1 << k) | (1 << ((k + 2) % 3))], ...side(c[k], c[(k + 1) % 3]).map((v) => [v, 1 << k])]);
    if (ring.length === 3) idx.push(...c);
    else clip(ring.map(([v, on]) => ({ v, on, at: at(v) })), idx);
  }
  if (count === n) return mesh;
  const out = { ...mesh, idx: Uint32Array.from(idx) };
  for (const k of kinds) { out[k] = new mesh[k].constructor(mesh[k].length + more[k].length); out[k].set(mesh[k]); out[k].set(more[k], mesh[k].length); }
  return out;
}

// The way from the drive to the parking place of house 16 went over that wall, as a ramp of 0.4 m. Its rows of vertices (z), and
// what they get: [z, height over the relief]. The parking place ends at z -11.6, 5 cm over the relief: the first part goes under it.
const WAY = { x: [49.9, 60.1], rows: [[-15.2, -15.2, -0.3], [-12.1, -11.6, 0.05], [-11.2, -11.0, 0.045], [-9.6, -9.6, 0.015]] };

/** Lays that way of `file` (kvartal.glb, readFlat.js) flat, in place. Returns how many vertices it moved. */
export function flattenWay(file, relief) {
  const { doc } = file;
  let moved = 0;
  const visit = (i, up) => {
    const n = doc.nodes[i], m = multiply(up, matrixOf(n));
    if (n.mesh !== undefined) for (const p of doc.meshes[n.mesh].primitives) {
      if (!/^k16_(kv_asphalt_lot|curb)$/.test(doc.materials[p.material].name)) continue;
      const { pos } = file.primitive(p);
      for (let v = 0; v < pos.length; v += 3) {
        const [x, y, z] = place(m, pos[v], pos[v + 1], pos[v + 2]), row = WAY.rows.find(([at]) => Math.abs(z - at) < 0.02);
        if (!row || x < WAY.x[0] || x > WAY.x[1]) continue;
        const to = y < -1.15 ? y - 0.2 : relief(x, row[1]) + row[2];      // the foot of its sides is in the ground
        // the axes of the part: it is turned about the vertical axis at most
        const dx = 0, dy = to - y, dz = row[1] - z;
        pos[v] += m[0] * dx + m[1] * dy + m[2] * dz;
        pos[v + 1] += m[4] * dx + m[5] * dy + m[6] * dz;
        pos[v + 2] += m[8] * dx + m[9] * dy + m[10] * dz;
        moved++;
      }
    }
    for (const c of n.children ?? []) visit(c, m);
  };
  for (const root of doc.scenes[doc.scene ?? 0].nodes) if (/^solid__V25_/.test(doc.nodes[root].name ?? '')) visit(root, IDENTITY);
  return moved;
}

// The curb between the drive and the parking places and the lawn with the flowers, not across the two ways in.
const CURBS = [[45.42, 49.98], [60.02, 76.38]], CURB_Z = -11.72, HALF = 0.075, TOP = 0.12, FOOT = -0.15, STONE = 1, JOINT = 0.008;      // m; lower than what a person or a car climbs (0.14)

/** The stones, as laySiteRoads() gives its parts: { meshes, solids }. */
export function yardCurbs(relief) {
  const pos = [], nor = [], uv = [], idx = [];
  const face = (corners, n, wide) => {
    const o = pos.length / 3, tall = Math.hypot(...[0, 1, 2].map((k) => corners[3][k] - corners[0][k]));
    pos.push(...corners.flat());
    for (const [u, v] of [[0, 0], [wide, 0], [wide, tall], [0, tall]]) { nor.push(...n); uv.push(0.4 * (corners[0][0] + u), 0.4 * v); }
    idx.push(o, o + 2, o + 1, o, o + 3, o + 2);
  };
  for (const [from, to] of CURBS) {
    const n = Math.round((to - from) / STONE);
    for (let i = 0; i < n; i++) {
      const x0 = from + (to - from) * i / n + JOINT, x1 = from + (to - from) * (i + 1) / n - JOINT, [a, b] = [x0, x1].map((x) => relief(x, CURB_Z)), [near, far] = [CURB_Z + HALF, CURB_Z - HALF], w = x1 - x0;
      face([[x0, a + TOP, near], [x1, b + TOP, near], [x1, b + TOP, far], [x0, a + TOP, far]], [0, 1, 0], w);
      face([[x0, a + FOOT, near], [x1, b + FOOT, near], [x1, b + TOP, near], [x0, a + TOP, near]], [0, 0, 1], w);
      face([[x1, b + FOOT, far], [x0, a + FOOT, far], [x0, a + TOP, far], [x1, b + TOP, far]], [0, 0, -1], w);
      face([[x0, a + FOOT, far], [x0, a + FOOT, near], [x0, a + TOP, near], [x0, a + TOP, far]], [-1, 0, 0], 2 * HALF);
      face([[x1, b + FOOT, near], [x1, b + FOOT, far], [x1, b + TOP, far], [x1, b + TOP, near]], [1, 0, 0], 2 * HALF);
    }
  }
  const mesh = { pos: Float32Array.from(pos), nor: Float32Array.from(nor), uv: Float32Array.from(uv), col: null, idx: Uint32Array.from(idx) }, material = 'k16_curb', section = 'R0_-1';
  return { meshes: [{ section, material, mesh }], solids: [{ section, material, ground: CURB, list: idx.flatMap((v) => pos.slice(3 * v, 3 * v + 3)) }] };
}
