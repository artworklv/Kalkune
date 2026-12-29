// The leaf of a door under the blows of the dead, as pieces that the game moves (game/zombies/door_view.gd). Wood: a hole for an arm
// at the height of a chest, with three shards that fly out of it, cracks from its corners, torn fibres in the cuts. Steel: one
// leaf that bends, and its lock. A leaf with glass falls as a whole.
//
// A place of the leaf: a = m along it, y = m over its lower edge, d = m through it (0 = the middle).
export const HOLE = { y: 1.35, w: 0.32, h: 0.38 };
export const PIECES = 10;             // at most; 0..5 round the hole, 6..8 the shards, 9 the handles
export const SHARDS = 6, LOCK = 9;
const GRID = 0.1;                     // m between the corners of a steel leaf that bends
const DENT = 0.034, DENT_R = 0.17;    // m

/** Numbers that depend only on `seed`. */
function random(seed) {
  let s = (seed * 2654435761 + 12345) >>> 0;
  return () => { s = (s + 0x6d2b79f5) >>> 0; let t = Math.imul(s ^ (s >>> 15), 1 | s); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

/** The half plane on the left of the way p → q: [x, y, c], a point is in it when x·a + y·b <= c. */
const left = ([ax, ay], [bx, by]) => { const x = by - ay, y = ax - bx, l = Math.hypot(x, y); return [x / l, y / l, (x * ax + y * ay) / l]; };
const turned = ([x, y, c]) => [-x, -y, -c];

/** The cells of a wooden leaf `w` × `h`: lists of half planes, each with `cut` = a crack goes there. */
export function cells(w, h, seed) {
  const r = random(seed), off = (m) => (r() - 0.5) * 2 * m, mid = w / 2, y = Math.min(HOLE.y, h - 0.45), x = HOLE.w / 2, up = HOLE.h / 2;
  const TL = [mid - x * 0.72 + off(0.02), y + up + off(0.02)], TR = [mid + x * 0.66 + off(0.02), y + up * 0.9 + off(0.02)], RM = [mid + x, y + off(0.05)];
  const BR = [mid + x * 0.7 + off(0.02), y - up + off(0.02)], BL = [mid - x * 0.62 + off(0.02), y - up * 0.92 + off(0.02)], LM = [mid - x, y + off(0.05)];
  // the cracks go up and down with the grain, and to the sides at the height of the fists
  const ray = {
    tl: left([TL[0] + off(0.05) - 0.02, h], TL), tr: left([TR[0] + off(0.05) + 0.02, h], TR), bl: left(BL, [BL[0] + off(0.06) - 0.03, 0]), br: left(BR, [BR[0] + off(0.06) + 0.03, 0]),
    l: left(LM, [0, LM[1] + off(0.12)]), r: left([w, RM[1] + off(0.12)], RM),
  };
  const rim = { top: left(TR, TL), lu: left(TL, LM), ll: left(LM, BL), bottom: left(BL, BR), rl: left(BR, RM), ru: left(RM, TR) };
  const all = Object.values(rim), out = (e) => turned(rim[e]);
  // left(p, q) = on the left of the way: the ways round the hole go against the clock, so the hole is on the left of each
  const list = [
    [out('top'), ray.tl, turned(ray.tr)], [out('bottom'), ray.bl, turned(ray.br)],
    [out('lu'), turned(ray.tl), turned(ray.l)], [out('ll'), ray.l, turned(ray.bl)], [out('ru'), ray.tr, turned(ray.r)], [out('rl'), ray.r, ray.br],
  ];
  const a = left([TL[0] + (TR[0] - TL[0]) * (0.36 + off(0.06)), TL[1]], [BL[0] + (BR[0] - BL[0]) * (0.28 + off(0.08)), BL[1]]);
  const b = left([TL[0] + (TR[0] - TL[0]) * (0.70 + off(0.06)), TL[1]], [BL[0] + (BR[0] - BL[0]) * (0.74 + off(0.08)), BL[1]]);
  list.push([...all, turned(a)], [...all, a, turned(b)], [...all, b]);
  return { list, hole: [TL, LM, BL, BR, RM, TR] };
}

/** The part of a polygon of corners [a, y, …] that is in the half plane. */
function clip(poly, [x, y, c]) {
  const out = [];
  for (let i = 0; i < poly.length; i++) {
    const p = poly[i], q = poly[(i + 1) % poly.length], s = x * p[0] + y * p[1] - c, t = x * q[0] + y * q[1] - c;
    if (s <= 0) out.push(p);
    if (s * t < 0) { const k = s / (s - t); out.push(p.map((v, n) => v + (q[n] - v) * k)); }
  }
  return out;
}

/** Meshes that grow: name -> { pos (a, y, d), nor, uv, piece }. */
class Meshes {
  /** `front` = 1 or −1: the order of the corners of a face that looks at the eye, as in the meshes of the leaf. */
  constructor(front) { this.of = new Map(); this.front = front; }
  poly(name, corners, piece) {
    if (!this.of.has(name)) this.of.set(name, { pos: [], nor: [], uv: [], piece: [], idx: [] });
    const m = this.of.get(name), first = m.piece.length;
    for (const [a, y, d, nx, ny, nd, u, v] of corners) { m.pos.push(a, y, d); m.nor.push(nx, ny, nd); m.uv.push(u, v); m.piece.push(piece); }
    for (let i = 2; i < corners.length; i++) m.idx.push(first, first + i - 1, first + i);
  }
  /** A flat face with the corners [a, y, d], its front in the direction `n`. */
  flat(name, corners, n, piece) {
    const [p, q, r] = corners, u = q.map((v, i) => v - p[i]), v = r.map((w, i) => w - p[i]);
    const c = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    const list = this.front * (c[0] * n[0] + c[1] * n[1] + c[2] * n[2]) < 0 ? [...corners].reverse() : corners;
    this.poly(name, list.map(([a, y, d]) => [a, y, d, ...n, (a + d) * 0.4, y * 0.4]), piece);
  }
}

/**
 * @param {object[]} parts   the meshes of the leaf in its places: { name, pos: [a, y, d, …], nor, uv, idx }
 * @param {{ w: number, h: number, how: 'wood' | 'steel' | 'glass', seed: number, dents?: number, side?: number, raw?: string }} o `dents` = how many
 *   blows a steel leaf took, `side` = 1 when they come from −d; `raw` = the material of the torn wood
 * @returns {{ name: string, pos: number[], nor: number[], uv: number[], piece: number[], idx: number[] }[]}
 */
export function breakLeaf(parts, { w, h, how, seed, dents = 0, side = 1, raw = 'raw' }) {
  const out = new Meshes(frontOf(parts)), size = parts.map(areaOf), all = size.reduce((a, b) => a + b, 0);
  const corners = ({ pos, nor, uv, idx }, t) => [0, 1, 2].map((k) => { const v = idx[t + k]; return [pos[3 * v], pos[3 * v + 1], pos[3 * v + 2], nor[3 * v], nor[3 * v + 1], nor[3 * v + 2], uv ? uv[2 * v] : 0, uv ? uv[2 * v + 1] : 0]; });
  const { list, hole } = how === 'wood' ? cells(w, h, seed) : { list: [[]], hole: null }, bend = how === 'steel' ? dentsOf(w, h, seed, dents, side) : null;
  let d0 = Infinity, d1 = -Infinity;
  for (const [n, p] of parts.entries()) {
    const main = size[n] > 0.2 * all;
    if (main) for (let i = 2; i < p.pos.length; i += 3) { d0 = Math.min(d0, p.pos[i]); d1 = Math.max(d1, p.pos[i]); }
    for (let t = 0; t < p.idx.length; t += 3) {
      const tri = corners(p, t);
      if (!main) { out.poly(p.name, tri, how === 'wood' ? near(list, tri) : LOCK); continue; }
      if (how === 'steel') { for (const q of grid(tri)) out.poly(p.name, q.map(bend), 0); continue; }
      list.forEach((planes, piece) => {
        let q = tri;
        for (const plane of planes) if (q.length) q = clip(q, plane);
        if (q.length > 2) out.poly(p.name, q, piece);
      });
    }
  }
  if (hole) torn(out, list, hole, w, h, d0, d1, raw, seed);
  return [...out.of].map(([name, m]) => ({ name, ...m }));
}

/** 1 = the corners of the faces go against the clock, −1 = with it (Godot, or a frame that is a mirror). */
function frontOf(parts) {
  let sum = 0;
  for (const { pos, nor, idx } of parts) for (let t = 0; t < idx.length; t += 3) {
    const [a, b, c] = [3 * idx[t], 3 * idx[t + 1], 3 * idx[t + 2]], u = [0, 1, 2].map((k) => pos[b + k] - pos[a + k]), v = [0, 1, 2].map((k) => pos[c + k] - pos[a + k]);
    sum += (u[1] * v[2] - u[2] * v[1]) * nor[a] + (u[2] * v[0] - u[0] * v[2]) * nor[a + 1] + (u[0] * v[1] - u[1] * v[0]) * nor[a + 2];
  }
  return sum < 0 ? -1 : 1;
}

function areaOf({ pos, idx }) {
  let sum = 0;
  for (let t = 0; t < idx.length; t += 3) {
    const [a, b, c] = [3 * idx[t], 3 * idx[t + 1], 3 * idx[t + 2]], u = [0, 1, 2].map((k) => pos[b + k] - pos[a + k]), v = [0, 1, 2].map((k) => pos[c + k] - pos[a + k]);
    sum += Math.hypot(u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]);
  }
  return sum;
}

/** The cell round the hole that has the most of a small part (a handle stays whole). */
function near(list, tri) {
  const a = (tri[0][0] + tri[1][0] + tri[2][0]) / 3, y = (tri[0][1] + tri[1][1] + tri[2][1]) / 3;
  const far = (planes) => Math.max(...planes.map(([x, z, c]) => x * a + z * y - c));
  return list.slice(0, SHARDS).reduce((best, planes, i, own) => (far(planes) < far(own[best]) ? i : best), 0);
}

/** The cuts: through the thickness d0..d1 of the leaf, and splinters round the hole along the grain. */
function torn(out, list, hole, w, h, d0, d1, raw, seed) {
  const r = random(seed + 7);
  list.forEach((planes, piece) => {
    let q = [[0, 0], [w, 0], [w, h], [0, h]];
    for (const plane of planes) if (q.length) q = clip(q, plane);
    for (let i = 0; i < q.length; i++) {
      const a = q[i], b = q[(i + 1) % q.length], plane = planes.find(([x, y, c]) => Math.abs(x * a[0] + y * a[1] - c) < 1e-6 && Math.abs(x * b[0] + y * b[1] - c) < 1e-6);
      if (plane && Math.hypot(a[0] - b[0], a[1] - b[1]) > 1e-4) out.flat(raw, [[...a, d0], [...b, d0], [...b, d1], [...a, d1]], [plane[0], plane[1], 0], piece);
    }
  });
  // the owner of each side of the hole, from the upper left corner against the clock
  const sides = [2, 3, 1, 5, 4, 0], at = (p, q, k) => [p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k];
  hole.forEach((p, i) => {
    const q = hole[(i + 1) % 6], level = Math.abs(p[0] - q[0]) > Math.abs(p[1] - q[1]), n = level ? 5 : 2, up = i === 2 ? 1 : -1;
    for (let k = 0; k < n; k++) {
      const a = at(p, q, (k + 0.05 + 0.2 * r()) / n), b = at(p, q, (k + 0.7 + 0.25 * r()) / n), tip = at(a, b, 0.3 + 0.4 * r()), d = d0 + (d1 - d0) * (0.15 + 0.7 * r()), long = level ? 0.04 + 0.09 * r() : 0.02 + 0.03 * r();
      const inward = level ? 0 : i < 2 ? 1 : -1, end = [tip[0] + inward * long * 0.5 + (r() - 0.5) * 0.015, tip[1] + (level ? up : r() < 0.5 ? 1 : -1) * long, d];
      const e = (d1 - d0) * 0.2, lo = Math.max(d0 + 0.002, d - e), hi = Math.min(d1 - 0.002, d + e);
      out.flat(raw, [[...a, lo], [...b, lo], end], [0, 0, -1], sides[i]);
      out.flat(raw, [[...a, hi], [...b, hi], end], [0, 0, 1], sides[i]);
      out.flat(raw, [[...a, lo], [...a, hi], end], [level ? -1 : 0, level ? 0 : 1, 0], sides[i]);
      out.flat(raw, [[...b, lo], [...b, hi], end], [level ? 1 : 0, level ? 0 : -1, 0], sides[i]);
    }
  });
}

/** A triangle in pieces that a dent can bend. */
function grid(tri) {
  let list = [tri];
  for (const axis of [0, 1]) {
    const next = [];
    for (const p of list) {
      const lo = Math.min(...p.map((v) => v[axis])), hi = Math.max(...p.map((v) => v[axis]));
      for (let k = Math.floor(lo / GRID + 1e-6); k * GRID < hi - 1e-6; k++) {
        const x = axis ? 0 : 1, y = axis ? 1 : 0, q = clip(clip(p, [x, y, (k + 1) * GRID]), [-x, -y, -k * GRID]);
        if (q.length > 2) next.push(q);
      }
    }
    list = next;
  }
  return list;
}

/** The leaf goes away from the blows: each one is a bowl, and the normals turn with it. */
function dentsOf(w, h, seed, n, side) {
  const r = random(seed), bowls = Array.from({ length: n }, (_, i) => [w / 2 + (i % 2 ? 0.13 : -0.13) + (r() - 0.5) * 0.12, Math.min(HOLE.y, h - 0.4) + (r() - 0.5) * 0.24, DENT * (0.7 + 0.6 * r()), DENT_R * (0.8 + 0.5 * r())]);
  return ([a, y, d, nx, ny, nd, u, v]) => {
    // the edges of the leaf are stiff
    const edge = Math.min(1, a / 0.12, (w - a) / 0.12, y / 0.12, (h - y) / 0.12);
    let z = 0, ga = 0, gy = 0;
    for (const [ca, cy, deep, R] of bowls) { const e = deep * Math.exp(-((a - ca) ** 2 + (y - cy) ** 2) / (R * R)) * Math.max(0, edge); z += e; ga -= 2 * e * (a - ca) / (R * R); gy -= 2 * e * (y - cy) / (R * R); }
    const s = Math.sign(nd) || 0, N = Math.abs(nd) > 0.7 ? [-s * side * ga, -s * side * gy, s] : [nx, ny, nd], l = Math.hypot(...N) || 1;
    return [a, y, d + side * z, N[0] / l, N[1] / l, N[2] / l, u, v];
  };
}
