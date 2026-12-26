// The collision of the site: the triangles of the bodies, cut where a hole or a crater took them. A body is a small part of a
// house (site.js), so a hole makes few of them new. The triangles are always cut from the whole ones: the order of the holes
// does not change the result.
import { CURB } from './ground.js';

/** The faces lower than this above the base ground go where the ground changed. */
export const LOW_UP = 0.45;
const FINE = 0.5;       // m: a piece at the edge of a hole is at most this far from its middle to a corner (the drawn edge goes 0.24 m to and fro)
const DEEP = 40;         // halvings of the longest side of a triangle

/** How deep in a hole the house is cut at a face with the normal height `ny`: 0 for walls, `slabCut` for floors, NaN for never. */
export function depthAt(plan, slabCut, ny, x, y, z) {
  if (plan.inStair(x, y, z)) return NaN;
  if (Math.abs(ny) < 0.5 || !plan.keepHorizontal(x, y, z)) return 0;
  return plan.slabCuttable(x, y, z) ? slabCut : NaN;
}

const mid = (a, b) => [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2, (a[2] + b[2]) / 2];
// the triangle in two, across its longest side: a long thin one makes few pieces
function halves(a, b, c) {
  const d = (p, q) => (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2, ab = d(a, b), bc = d(b, c), ca = d(c, a);
  if (ab >= bc && ab >= ca) { const m = mid(a, b); return [[a, m, c], [m, b, c]]; }
  if (bc >= ca) { const m = mid(b, c); return [[a, b, m], [a, m, c]]; }
  const m = mid(c, a);
  return [[a, b, m], [m, b, c]];
}
const boxOf = (a, b, c) => [Math.min(a[0], b[0], c[0]), Math.min(a[1], b[1], c[1]), Math.min(a[2], b[2], c[2]), Math.max(a[0], b[0], c[0]), Math.max(a[1], b[1], c[1]), Math.max(a[2], b[2], c[2])];

/** Distance to the union of the spheres `holes`. */
export function holeDist(holes, x, y, z) {
  let d = Infinity;
  for (const h of holes) d = Math.min(d, Math.hypot(x - h[0], y - h[1], z - h[2]) - h[3]);
  return d;
}

// the part of a small triangle where `value` >= 0, linear between its corners
function clipFine(a, b, c, value, out) {
  const p = [a, b, c], v = p.map((q) => value(q)), keep = [];
  for (let i = 0; i < 3; i++) {
    const j = (i + 1) % 3;
    if (v[i] >= 0) keep.push(p[i]);
    if ((v[i] >= 0) !== (v[j] >= 0)) {
      const t = v[i] / (v[i] - v[j]);
      keep.push([p[i][0] + (p[j][0] - p[i][0]) * t, p[i][1] + (p[j][1] - p[i][1]) * t, p[i][2] + (p[j][2] - p[i][2]) * t]);
    }
  }
  for (let i = 1; i + 1 < keep.length; i++) out.push(keep[0], keep[i], keep[i + 1]);
}

/** The part of the triangle that lies at least `depth` out of (+) or in (-) the union of `holes`. */
export function clipHoles(a, b, c, holes, depth, out, level = 0) {
  const m = [(a[0] + b[0] + c[0]) / 3, (a[1] + b[1] + c[1]) / 3, (a[2] + b[2] + c[2]) / 3], far = (p) => Math.hypot(p[0] - m[0], p[1] - m[1], p[2] - m[2]);
  const reach = Math.max(far(a), far(b), far(c)), s = holeDist(holes, ...m) - depth;
  if (s - reach >= 0) { out.push(a, b, c); return; }
  if (s + reach < 0) return;
  if (reach < FINE || level > DEEP) { clipFine(a, b, c, (p) => holeDist(holes, ...p) - depth, out); return; }
  for (const t of halves(a, b, c)) clipHoles(...t, holes, depth, out, level + 1);
}

/** The cut rule of a house on the triangles of its frame. */
export function createRule(plan, slabCut) {
  const part = (r, b) => b[3] > r[0] && b[0] < r[2] && b[5] > r[1] && b[2] < r[3] && !(b[0] >= r[0] && b[3] <= r[2] && b[2] >= r[1] && b[5] <= r[3]);
  const at = (ny, p) => depthAt(plan, slabCut, ny, ...p);
  // the rule is not the same all over the box `b`
  function mixed(ny, b, m) {
    if (plan.floorAt) {
      const y = plan.floorAt(m[0], m[2]);
      return (b[1] < y - 0.01 && b[4] > y + 0.05) || !!plan.partly?.(...b);
    }
    if (plan.stairs.some((r) => part(r, b) || (r.length > 4 && b[1] < r[4] && b[4] > r[4] && b[3] > r[0] && b[0] < r[2] && b[5] > r[1] && b[2] < r[3]))) return true;
    if (Math.abs(ny) < 0.5) return false;
    const inside = plan.inside(m[0], m[2], 0.01);
    return plan.keeps.some((r) => part(r, b)) || [[0, 2], [3, 2], [0, 5], [3, 5]].some(([i, k]) => plan.inside(b[i], b[k], 0.01) !== inside);
  }
  // the planes [axis, place] where the rule can change in the box `b`: a triangle that is cut there has one rule for each part
  const all = plan.floorAt ? [] : [...plan.stairs, ...plan.keeps, ...plan.out.map((r) => [r[0] - 0.01, r[1] - 0.01, r[2] + 0.01, r[3] + 0.01])];
  function planes(b) {
    const out = [];
    for (const r of all) {
      if (b[3] <= r[0] || b[0] >= r[2] || b[5] <= r[1] || b[2] >= r[3]) continue;
      for (const [axis, v] of [[0, r[0]], [2, r[1]], [0, r[2]], [2, r[3]], [1, r[4] ?? Infinity]]) if (b[axis] < v - 1e-6 && b[axis + 3] > v + 1e-6 && !out.some((p) => p[0] === axis && p[1] === v)) out.push([axis, v]);
    }
    return out;
  }
  function split(tris, [axis, v]) {
    return tris.flatMap((p) => {
      const sides = [[], []];
      for (let i = 0; i < 3; i++) {
        const q = p[(i + 1) % 3], d = p[i][axis] - v, e = q[axis] - v;
        if (d <= 0) sides[0].push(p[i]);
        if (d >= 0) sides[1].push(p[i]);
        if (d * e < 0) { const t = d / (d - e), x = [0, 1, 2].map((k) => p[i][k] + (q[k] - p[i][k]) * t); sides[0].push(x); sides[1].push(x); }
      }
      return sides.flatMap((s) => s.slice(2).map((_, i) => [s[0], s[i + 1], s[i + 2]]));
    });
  }
  /** The part of a triangle (frame of the house) that the holes leave. */
  function clip(a, b, c, ny, holes, out) {
    if (plan.floorAt) { clipMixed(a, b, c, ny, holes, out); return; }
    let tris = [[a, b, c]];
    const box = boxOf(a, b, c), m = [(a[0] + b[0] + c[0]) / 3, (a[1] + b[1] + c[1]) / 3, (a[2] + b[2] + c[2]) / 3];
    if (mixed(ny, box, m)) for (const p of planes(box)) tris = split(tris, p);
    for (const t of tris) {
      const d = at(ny, [0, 1, 2].map((k) => (t[0][k] + t[1][k] + t[2][k]) / 3));
      if (Number.isNaN(d)) out.push(...t); else clipHoles(...t, holes, d, out);
    }
  }
  // the rule changes at a turned line: small pieces, each with the rule at its middle
  function clipMixed(a, b, c, ny, holes, out, level = 0) {
    const box = boxOf(a, b, c), m = [(a[0] + b[0] + c[0]) / 3, (a[1] + b[1] + c[1]) / 3, (a[2] + b[2] + c[2]) / 3];
    if (!mixed(ny, box, m)) {
      const d = at(ny, m);
      if (Number.isNaN(d)) out.push(a, b, c); else clipHoles(a, b, c, holes, d, out, level);
      return;
    }
    const reach = Math.max(...[a, b, c].map((p) => Math.hypot(p[0] - m[0], p[1] - m[1], p[2] - m[2]))), s = holeDist(holes, ...m);
    if (s - reach > 0) { out.push(a, b, c); return; }
    if (reach < 0.2 || level > DEEP) { if (!(s < at(ny, m))) out.push(a, b, c); return; }
    for (const t of halves(a, b, c)) clipMixed(...t, ny, holes, out, level + 1);
  }
  return { at, clip };
}

const normalY = (a, b, c) => {
  const e = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], f = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
  const x = e[1] * f[2] - e[2] * f[1], y = e[2] * f[0] - e[0] * f[2], z = e[0] * f[1] - e[1] * f[0];
  return y / (Math.hypot(x, y, z) || 1);
};

/**
 * @param {object[]} bodies   { house (-1 = the yard), yard (never cut by holes), ground (kind or null), faces: Float32Array }
 * @param {object[]} insts    the houses (index.js): plan, rule, holes, field, local, world, y
 * @param {object} terrain    terrain.js
 */
export function createSolids(bodies, insts, terrain) {
  const box = (faces) => {
    const b = [Infinity, Infinity, Infinity, -Infinity, -Infinity, -Infinity];
    for (let i = 0; i < faces.length; i++) { const k = i % 3; if (faces[i] < b[k]) b[k] = faces[i]; if (faces[i] > b[k + 3]) b[k + 3] = faces[i]; }
    return b;
  };
  const list = new Map();      // id -> body; the numbers of the site, the names of the tiles
  bodies.forEach((b, id) => list.set(id, { ...b, id, box: box(b.faces), cut: false }));
  // one column of 16 m -> the bodies over it
  const SIZE = 16, grid = new Map(), key = (i, k) => (i + 4096) * 8192 + k + 4096;
  const each = (b, fn) => { for (let i = Math.floor(b[0] / SIZE); i <= Math.floor(b[3] / SIZE); i++) for (let k = Math.floor(b[2] / SIZE); k <= Math.floor(b[5] / SIZE); k++) fn(key(i, k)); };
  const enter = (b) => each(b.box, (k) => { if (!grid.has(k)) grid.set(k, new Set()); grid.get(k).add(b); });
  const leave = (b) => each(b.box, (k) => grid.get(k).delete(b));
  for (const b of list.values()) enter(b);
  /** The bodies whose box meets the box `b`. */
  function near(b) {
    const out = new Set();
    each(b, (k) => { for (const s of grid.get(k) ?? []) if (s.box[0] <= b[3] && s.box[3] >= b[0] && s.box[1] <= b[4] && s.box[4] >= b[1] && s.box[2] <= b[5] && s.box[5] >= b[2]) out.add(s); });
    return out;
  }

  // a low face near the changed ground: its pieces outside the changed ground
  function clipGround(a, b, c, out, level = 0) {
    const r = boxOf(a, b, c), gone = terrain.goneIn(r[0], r[2], r[3], r[5]);
    if (gone === 0) { out.push(a, b, c); return; }
    if (gone === 1) return;
    if (Math.max(r[3] - r[0], r[4] - r[1], r[5] - r[2]) < 0.3 || level > DEEP) {
      if (!terrain.dugAt((a[0] + b[0] + c[0]) / 3, (a[2] + b[2] + c[2]) / 3)) out.push(a, b, c);
      return;
    }
    for (const t of halves(a, b, c)) clipGround(...t, out, level + 1);
  }

  /** The faces of a body now. */
  function facesOf(s) {
    const { faces, tile } = s, H = insts[s.house] ?? insts[0], holed = !tile && !s.yard && H.cutting;
    const [bx0, by0, bz0, bx1, by1, bz1] = s.box;
    const holes = holed ? H.holesW.filter(([x, y, z, r]) => Math.hypot(Math.max(bx0 - x, 0, x - bx1), Math.max(by0 - y, 0, y - by1), Math.max(bz0 - z, 0, z - bz1)) < r) : [];
    const boxes = holed && H.field.boxes > 0, dug = terrain.near(bx0 - 0.3, bz0 - 0.3, bx1 + 0.3, bz1 + 0.3);
    s.cut = false;
    if (!holes.length && !boxes && !dug) return faces;
    const out = [], piece = [], v = (i) => [faces[i], faces[i + 1], faces[i + 2]];
    const game = (p) => { const [x, z] = H.world(p[0], p[2]); return [x, p[1] + H.y, z]; };
    for (let i = 0; i < faces.length; i += 9) {
      const a = v(i), b = v(i + 3), c = v(i + 6), t = boxOf(a, b, c), mx = (a[0] + b[0] + c[0]) / 3, my = (a[1] + b[1] + c[1]) / 3, mz = (a[2] + b[2] + c[2]) / 3;
      const [lx, lz] = H.local(mx, mz);
      if (boxes && !H.plan.inside(lx, lz, 0.03) && H.field.read(1, lx, my - H.y, lz) < 0.04) { s.cut = true; continue; }
      const low = tile ? t[1] <= terrain.groundAt(mx, mz) + LOW_UP : !H.plan.inside(lx, lz, 0.03) && my < terrain.baseY(mx, mz) + LOW_UP;
      if (dug && low && terrain.near(t[0] - 0.3, t[2] - 0.3, t[3] + 0.3, t[5] + 0.3)) {
        s.cut = true;
        clipGround(a, b, c, out);
        continue;
      }
      const reach = holes.filter(([x, y, z, r]) => Math.hypot(Math.max(t[0] - x, 0, x - t[3]), Math.max(t[1] - y, 0, y - t[4]), Math.max(t[2] - z, 0, z - t[5])) < r);
      if (!reach.length) { out.push(a, b, c); continue; }
      s.cut = true;
      piece.length = 0;
      const L = (p) => { const [x, z] = H.local(p[0], p[2]); return [x, p[1] - H.y, z]; };
      H.rule.clip(L(a), L(b), L(c), normalY(a, b, c), reach.map(([x, y, z, r]) => { const [hx, hz] = H.local(x, z); return [hx, y - H.y, hz, r]; }), piece);
      for (const p of piece) out.push(H.turned ? game(p) : p);
    }
    if (!s.cut) return faces;
    const flat = new Float32Array(out.length * 3);
    out.forEach((p, i) => flat.set(p, 3 * i));
    return flat;
  }

  return {
    list, near, facesOf,
    set(id, faces, ground) {
      if (list.has(id)) leave(list.get(id));
      const s = { house: -1, yard: true, tile: true, ground, faces, id, box: box(faces), cut: false };
      list.set(id, s);
      enter(s);
      return s;
    },
    drop(id) {
      if (!list.has(id)) return;
      leave(list.get(id));
      list.delete(id);
    },
    /** Calls fn(a, b, c, kind) for the whole ground triangles over the rectangle. */
    ground(x0, z0, x1, z1, fn) {
      for (const s of near([x0, -1e4, z0, x1, 1e4, z1])) {
        if (s.ground === null || s.ground === CURB) continue;
        const f = s.faces;
        for (let i = 0; i < f.length; i += 9) {
          if (Math.max(f[i], f[i + 3], f[i + 6]) < x0 || Math.min(f[i], f[i + 3], f[i + 6]) > x1 || Math.max(f[i + 2], f[i + 5], f[i + 8]) < z0 || Math.min(f[i + 2], f[i + 5], f[i + 8]) > z1) continue;
          fn([f[i], f[i + 1], f[i + 2]], [f[i + 3], f[i + 4], f[i + 5]], [f[i + 6], f[i + 7], f[i + 8]], s.ground);
        }
      }
    },
    /** The height of the first solid point straight below (x, y, z), at most `max` m; -Infinity = nothing. */
    below(x, y, z, max) {
      let best = -Infinity;
      for (const s of near([x, y - max, z, x, y, z])) {
        const f = s.faces, H = insts[s.house] ?? insts[0];
        for (let i = 0; i < f.length; i += 9) {
          const ax = f[i], az = f[i + 2], bx = f[i + 3], bz = f[i + 5], cx = f[i + 6], cz = f[i + 8], d = (bz - cz) * (ax - cx) + (cx - bx) * (az - cz);
          if (Math.abs(d) < 1e-9) continue;
          const u = ((bz - cz) * (x - cx) + (cx - bx) * (z - cz)) / d, v = ((cz - az) * (x - cx) + (ax - cx) * (z - cz)) / d;
          if (u < 0 || v < 0 || u + v > 1) continue;
          const h = u * f[i + 1] + v * f[i + 4] + (1 - u - v) * f[i + 7];
          if (h > y || h < y - max || h <= best) continue;
          const mx = (ax + bx + cx) / 3, my = (f[i + 1] + f[i + 4] + f[i + 7]) / 3, mz = (az + bz + cz) / 3, [lx, lz] = H.local(mx, mz);
          if (!s.yard && H.cutting) {
            if (!H.plan.inside(lx, lz, 0.03) && H.field.read(1, lx, my - H.y, lz) < 0.04) continue;
            const [px, pz] = H.local(x, z);
            if (H.sdf(px, h - H.y, pz) < H.rule.at(1, [px, h - H.y, pz])) continue;
          }
          if (terrain.dugAt(x, z) && !H.plan.inside(lx, lz, 0.03) && my < terrain.baseY(mx, mz) + LOW_UP) continue;
          best = h;
        }
      }
      if (terrain.dugAt(x, z)) { const h = terrain.surfaceY(x, z); if (h <= y && h > best) best = h; }
      return best >= y - max ? best : -Infinity;
    },
    /** The triangles within `r` of a point as they are now, flat. */
    facesNear([x, y, z], r) {
      const out = [];
      for (const s of near([x - r, y - r, z - r, x + r, y + r, z + r])) {
        const f = s.cut ? facesOf(s) : s.faces;
        for (let i = 0; i < f.length; i += 9) {
          if ([x, y, z].every((p, k) => Math.max(f[i + k], f[i + 3 + k], f[i + 6 + k]) >= p - r && Math.min(f[i + k], f[i + 3 + k], f[i + 6 + k]) <= p + r)) for (let k = 0; k < 9; k++) out.push(f[i + k]);
        }
      }
      return Float32Array.from(out);
    },
  };
}
