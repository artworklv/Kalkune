// The balconies that break off (houses 16 and 20). When the holes take a large part of the slab or of its support at the wall,
// the balcony tips about the wall, falls as one body and breaks into pieces at the first hard impact; it takes the balconies
// below it. Which ones break follows from the list of holes: the same on every client. This file finds them and makes the
// geometry; game/destruction/balcony.gd moves it.
//
// The balcony and its pieces keep the damage of the break: the shader cuts them with the holes that the balcony had then, at
// their place before the fall (3 numbers of each corner); the liners of its slab and its rods go with them; a piece that the
// holes took nearly all of does not fall.
//
// The frame of the hinge: the bottom of the slab at the wall; x along the facade, y up, z out of the facade.
import { edgeJag, jag, rng } from './noise.js';
import { Sink } from './sink.js';
import { tube } from './liners.js';

/** The holes that a balcony takes with it (the nearest): FALL_HOLES of game/world/holes.gdshaderinc. */
export const FALL_HOLES = 16;
const G = 9.81, TIP = 7;      // rad/s²: the turn about the hinge

export function balconiesOf(plan) {
  return plan.balconies.map((b, i) => {
    const front = b.wall < 5;
    return {
      i, ...b, front, broken: false,
      // what breaks off: slab, lip, parapet, rails, up to the facade
      lo: [b.X0 - 0.03, b.Y - 0.32, front ? b.Z0 - 0.08 : b.wall + 0.004], hi: [b.X1 + 0.03, b.Y + 1.3, front ? b.wall - 0.004 : b.Z1 + 0.08],
    };
  });
}

/** The parts of a balcony, boxes [x0, x1, y0, y1, z0, z1] in the frame of the hinge. */
function partsOf(b) {
  const L = b.X1 - b.X0, D = Math.abs((b.front ? b.Z0 : b.Z1) - b.wall), x0 = -L / 2, x1 = L / 2;
  return {
    L, D, x0, x1, slab: [x0, x1, 0.16, 0.26, 0, D], support: [x0, x1, 0, 0.16, 0, D * 0.2],
    screens: [[x0 + 0.03, -0.025, 0.34, 1.2, D, D + 0.02], [0.025, x1 - 0.03, 0.34, 1.2, D, D + 0.02]],
    sides: [x0, x1].map((xs) => [[xs - 0.015, xs + 0.015, 0.34, 1.2, 0, D], [xs - 0.025, xs + 0.025, 1.265, 1.315, 0, D]]),
    front: [...[x0, 0, x1].map((xp) => [xp - 0.025, xp + 0.025, 0.26, 1.29, D - 0.025, D + 0.025]), [x0, x1, 1.265, 1.315, D - 0.025, D + 0.025]],
  };
}

// A convex prism: polygon `poly` ([u, v], counterclockwise) in the plane of the axes `a`, `b` (0 = x, 1 = y, 2 = z), from `t0` to
// `t1` along the third axis. Flat normals, UVs in metres x 0.6. Returns triangles { p: [3 points], n, t: [3 uv] }.
function prism(poly, a, b, t0, t1) {
  const w = 3 - a - b, out = [], sign = (a + 1) % 3 === b ? 1 : -1;
  const P = ([u, v], t) => { const p = [0, 0, 0]; p[a] = u; p[b] = v; p[w] = t; return p; };
  const tri = (p, n, t) => out.push(sign > 0 ? { p, n, t } : { p: [p[0], p[2], p[1]], n, t: [t[0], t[2], t[1]] });
  const cap = (s) => { const n = [0, 0, 0]; n[w] = s; return n; };
  for (let i = 1; i < poly.length - 1; i++) {
    const q = [poly[0], poly[i], poly[i + 1]], t = q.map(([u, v]) => [u * 0.6, v * 0.6]);
    tri(q.map((c) => P(c, t1)), cap(1), t);
    tri([P(q[0], t0), P(q[2], t0), P(q[1], t0)], cap(-1), [t[0], t[2], t[1]]);
  }
  poly.forEach((c, i) => {
    const d = poly[(i + 1) % poly.length], l = Math.hypot(d[0] - c[0], d[1] - c[1]) || 1, n = [0, 0, 0], len = l * 0.6, h0 = t0 * 0.6, h1 = t1 * 0.6;
    n[a] = (d[1] - c[1]) / l;
    n[b] = -(d[0] - c[0]) / l;
    const q = [P(c, t0), P(d, t0), P(d, t1), P(c, t1)];
    tri([q[0], q[1], q[2]], n, [[0, h0], [len, h0], [len, h1]]);
    tri([q[0], q[2], q[3]], n, [[0, h0], [len, h1], [0, h1]]);
  });
  return out;
}
// each face of a box shows the whole texture, as the boxes of the old game
function box([x0, x1, y0, y1, z0, z1]) {
  const out = prism([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], 0, 1, z0, z1), size = [x1 - x0, y1 - y0, z1 - z0], low = [x0, y0, z0];
  for (const f of out) {
    const axes = Math.abs(f.n[0]) > 0.5 ? [2, 1] : Math.abs(f.n[1]) > 0.5 ? [0, 2] : [0, 1];
    f.t = f.p.map((p) => axes.map((k) => (p[k] - low[k]) / size[k]));
  }
  return out;
}
const centroid = (poly) => poly.reduce((s, [u, v]) => [s[0] + u / poly.length, s[1] + v / poly.length], [0, 0]);
const corners = (tris) => [...new Map(tris.flatMap((f) => f.p).map((p) => [p.map((v) => v.toFixed(4)).join(), p])).values()];

/** The pieces of a broken balcony: { faces, c (the middle), material, hull | boxes, density, rods, flat, zone }. */
function shatter(b, r) {
  const P = partsOf(b), { D, x0, x1, L } = P, out = [], n = L > 3 ? 4 : 3, cuts = [];
  // the slab: cuts across it, slanting, at random places
  for (let i = 1; i < n; i++) {
    const x = x0 + L * i / n + (r() - 0.5) * L / n * 0.5;
    cuts.push([x + (r() - 0.5) * 0.35, x + (r() - 0.5) * 0.35]);      // at the wall (z = 0), at the edge (z = D)
  }
  const edges = [[x0, x0], ...cuts, [x1, x1]];
  for (let i = 0; i < n; i++) {
    const [a0, aD] = edges[i], [b0, bD] = edges[i + 1], poly = [[0, a0], [D, aD], [D, bD], [0, b0]], [cz, cx] = centroid(poly), rods = [];
    // bars stick out of the breaks
    for (const [k, [e0, eD], dir] of [[i, edges[i], -1], [i + 1, edges[i + 1], 1]]) {
      if (k === 0 || k === n) continue;
      for (let j = 0; j < 3; j++) {
        const t = (j + 0.5 + (r() - 0.5) * 0.5) / 3, len = 0.08 + r() * 0.22, at = [e0 + (eD - e0) * t, 0.21, D * t], bend = (r() - 0.3) * 0.8;
        rods.push([at, [at[0] + dir * len * Math.cos(bend), at[1] - len * Math.sin(bend), at[2]]]);
      }
    }
    const faces = prism(poly, 2, 0, 0.16, 0.26);
    // zone: the edges at the wall and at the front; the liners and the rods of the holes in it go with this piece
    out.push({ faces, c: [cx, 0.21, cz], material: 'concrete', hull: corners(faces), density: 2400, rods, flat: 1, zone: [a0, aD, b0, bD] });
  }
  const middle = (q) => [(q[0] + q[1]) / 2, (q[2] + q[3]) / 2, (q[4] + q[5]) / 2];
  // the support beam in two
  const xs = x0 + L * (0.3 + r() * 0.4);
  for (const q of [[x0, xs, 0, 0.16, 0, D * 0.2], [xs, x1, 0, 0.16, 0, D * 0.2]]) out.push({ faces: box(q), c: middle(q), material: 'concrete', boxes: [q], density: 2400, rods: [], flat: 1 });
  // each screen cracks along a slanting line
  for (const [a, c, y0, y1, z0, z1] of P.screens) {
    const xt = a + (c - a) * (0.25 + r() * 0.5), xb = a + (c - a) * (0.25 + r() * 0.5);
    for (const poly of [[[a, y0], [xb, y0], [xt, y1], [a, y1]], [[xb, y0], [c, y0], [c, y1], [xt, y1]]]) {
      const faces = prism(poly, 0, 1, z0, z1);
      out.push({ faces, c: [...centroid(poly), (z0 + z1) / 2], material: 'screen', hull: corners(faces), density: 1600, rods: [], flat: 2 });
    }
  }
  // the frames: in front (posts and rail), at each side
  for (const boxes of [P.front, ...P.sides]) {
    const lo = [0, 2, 4].map((k) => Math.min(...boxes.map((q) => q[k]))), hi = [1, 3, 5].map((k) => Math.max(...boxes.map((q) => q[k])));
    out.push({ faces: boxes.flatMap(box), c: lo.map((v, k) => (v + hi[k]) / 2), material: 'metal', boxes, density: 600, rods: [], flat: boxes === P.front ? 2 : 3 });
  }
  return out;
}

const qmul = ([ax, ay, az, aw], [bx, by, bz, bw]) => [aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz];
const turnBy = (axis, a) => { const q = [0, 0, 0, Math.cos(a / 2)]; q[axis] = Math.sin(a / 2); return q; };
const rotate = (q, v) => qmul(qmul(q, [...v, 0]), [-q[0], -q[1], -q[2], q[3]]).slice(0, 3);

/**
 * @param {object} H      a house of index.js: plan, holes, field, liners, balconies, slabCut, sdf, world, y
 * @param {object} solids solid.js: below
 * @param {object} terrain
 */
export function createBalconies(H, solids, terrain) {
  const heap = new Map();      // 0.5 m of the ground -> the top of the heap
  // the frame of the hinge <-> the frame of the house; the balconies of the front turn half round
  const toHouse = (b, [x, y, z]) => (b.front ? [(b.X0 + b.X1) / 2 - x, b.Y - 0.3 + y, b.wall - z] : [(b.X0 + b.X1) / 2 + x, b.Y - 0.3 + y, b.wall + z]);
  const toHinge = (b, [x, y, z]) => (b.front ? [(b.X0 + b.X1) / 2 - x, y - b.Y + 0.3, b.wall - z] : [x - (b.X0 + b.X1) / 2, y - b.Y + 0.3, z - b.wall]);
  const turnOf = (b, n) => (b.front ? [-n[0], n[1], -n[2]] : n);
  const gap = (b, [x, y, z]) => Math.hypot(Math.max(b.lo[0] - x, 0, x - b.hi[0]), Math.max(b.lo[1] - y, 0, y - b.hi[1]), Math.max(b.lo[2] - z, 0, z - b.hi[2]));
  /** The highest solid point below, in the frame of the house. */
  const below = (x, y, z) => { const [gx, gz] = H.world(x, z), h = solids.below(gx, y + H.y, gz, 40); return h === -Infinity ? terrain.baseY(gx, gz) - H.y : h - H.y; };

  // the share of the slab and of its support row at the wall that the holes took
  function damage(b) {
    let cut = 0, all = 0, sup = 0, supAll = 0;
    const y = b.Y - 0.09;
    for (let i = 0; i < 9; i++) for (let j = 0; j < 4; j++) {
      const x = b.X0 + 0.1 + (b.X1 - b.X0 - 0.2) * i / 8, z = b.Z0 + 0.08 + (b.Z1 - b.Z0 - 0.16) * j / 3, gone = H.sdf(x, y, z) + jag(x, y, z) < H.slabCut;
      all++;
      if (gone) cut++;
      if (j === (b.front ? 3 : 0)) { supAll++; if (gone) sup++; }
    }
    return { slab: cut / all, support: sup / supAll };
  }

  function breakOff(b, still, delay, out) {
    if (b.broken) return;
    b.broken = true;
    // the damage that it takes with it, before the house loses it
    const near = H.holes.map((h) => [h, gap(b, h) - h[3]]).filter(([, d]) => d < 0).sort((p, q) => p[1] - q[1]).slice(0, FALL_HOLES).map(([h]) => h);
    const liner = new Sink(), sl = H.liners.slabs.find((s) => s.balcony === b);
    for (const h of near) H.liners.slab(sl, ...h, liner);
    const rods = H.liners.rods().filter((rod) => !rod.anchor && gap(b, rod.base) <= 0 && !H.liners.rodGone(rod)).map((rod) => ({ base: toHinge(b, rod.base), pts: rod.pts.map((p) => toHinge(b, p)) }));
    H.field.addBox(b.lo, b.hi);
    const r = rng(1000 + b.i), dir = [0, 0, b.front ? -1 : 1];
    // the slab bars stay in the facade, bent down
    for (let x = b.X0 + 0.12; x < b.X1 - 0.08; x += 0.2) H.liners.addRod(r, [x, b.Y - 0.09, b.wall], dir, [0, -1.4, 0], 0.75, 0, true);
    const f = { b, delay, near, tipTo: 0.35 + r() * 0.5, spin: null, meshes: [], pieces: [], still };
    out.push(f);
    // the balconies below it: it falls on them after the turn
    const mx = (b.X0 + b.X1) / 2, z = b.wall + (b.front ? -0.4 : 0.4), y = b.Y - 0.35, tip = Math.sqrt(2 * f.tipTo / TIP);
    for (let guard = 0; guard < 8; guard++) {
      const h = below(mx, y, z), next = H.balconies.find((o) => !o.broken && mx > o.lo[0] && mx < o.hi[0] && z > o.lo[2] - 0.3 && z < o.hi[2] + 0.3 && h > o.lo[1] - 0.05 && h < o.hi[1]);
      if (!next) break;
      breakOff(next, still, delay + tip + Math.sqrt(Math.max(0, 2 * (y - h) / G)), out);
    }
    const pick = (dst, c, fits) => {
      const s = new Sink(3, true);
      for (let i = 0; i < liner.pos.length; i += 9) {
        const p = [0, 3, 6].map((k) => liner.pos.slice(i + k, i + k + 3)), m = toHinge(b, [0, 1, 2].map((k) => (p[0][k] + p[1][k] + p[2][k]) / 3));
        if (!fits(m[0], m[2])) continue;
        const q = p.map((v) => toHinge(b, v).map((w, k) => w - c[k])), t = [0, 1, 2].map((k) => liner.uv.slice((i / 3 + k) * 2, (i / 3 + k) * 2 + 2));
        // the liner is clockwise already
        s.tri(q[0], q[2], q[1], turnOf(b, liner.nor.slice(i, i + 3)), t[0], t[2], t[1], [p[0], p[2], p[1]]);
      }
      if (s.count) dst.push({ material: 'liner', sink: s });
      const bars = new Sink();
      for (const rod of rods) if (fits(rod.base[0], rod.base[2])) tube(rod.pts.map((p) => p.map((v, k) => v - c[k])), bars, [0]);
      if (bars.count) dst.push({ material: 'rebar', sink: bars });
    };
    const solid = (dst, material, faces, c) => {
      const s = new Sink(3);
      for (const g of faces) s.tri(...g.p.map((p) => p.map((v, k) => v - c[k])), g.n, ...g.t, g.p.map((p) => toHouse(b, p)));
      dst.push({ material, sink: s });
    };
    const P = partsOf(b), O = [0, 0, 0];
    if (!still) {
      f.spin = [r(), r(), r()];
      solid(f.meshes, 'concrete', [...box(P.slab), ...box(P.support)], O);
      solid(f.meshes, 'screen', P.screens.flatMap(box), O);
      solid(f.meshes, 'metal', [...P.sides.flat(), ...P.front].flatMap(box), O);
      pick(f.meshes, O, () => true);
    }
    for (const s of shatter(b, r)) {
      if (near.length && remains(b, near, s) < 0.15) continue;
      const piece = { c: s.c, density: s.density, hull: s.hull?.map((p) => p.map((v, k) => v - s.c[k])) ?? null, boxes: s.boxes?.map((q) => q.map((v, k) => v - s.c[k >> 1])) ?? null, meshes: [], rest: null };
      solid(piece.meshes, s.material, s.faces, s.c);
      if (s.rods.length) {
        const bars = new Sink();
        for (const rod of s.rods) tube(rod.map((p) => p.map((v, k) => v - s.c[k])), bars, [0]);
        piece.meshes.push({ material: 'rebar', sink: bars });
      }
      if (s.zone) pick(piece.meshes, s.c, (x, zz) => { const [a0, aD, b0, bD] = s.zone, t = Math.min(1, Math.max(0, zz / P.D)); return x >= a0 + (aD - a0) * t && x < b0 + (bD - b0) * t; });
      if (still) piece.rest = lay(b, s, piece, r);
      f.pieces.push(piece);
    }
  }

  // the share of a piece that its holes left (samples in its box)
  function remains(b, near, s) {
    const all = s.faces.flatMap((g) => g.p), lo = [0, 1, 2].map((k) => Math.min(...all.map((p) => p[k]))), hi = [0, 1, 2].map((k) => Math.max(...all.map((p) => p[k])));
    let kept = 0;
    for (let i = 0; i < 4; i++) for (let j = 0; j < 3; j++) for (let k = 0; k < 4; k++) {
      const [x, y, z] = toHouse(b, [lo[0] + (hi[0] - lo[0]) * (i + 0.5) / 4, lo[1] + (hi[1] - lo[1]) * (j + 0.5) / 3, lo[2] + (hi[2] - lo[2]) * (k + 0.5) / 4]);
      let d = 1;
      for (const h of near) d = Math.min(d, Math.hypot(x - h[0], y - h[1], z - h[2]) - h[3]);
      if (Math.max(d, -1) + edgeJag(x, y, z) >= (s.zone ? H.slabCut : 0)) kept++;
    }
    return kept / 48;
  }

  // A piece of a balcony that fell before the player came: in a heap on the ground under it. The slab parts lie as they are, the
  // screens and the front frame on their back, the side frames on their side. { at, q } in the frame of the house.
  function lay(b, s, piece, r) {
    let q = turnBy(1, (r() - 0.5) * 0.9);
    if (s.flat === 2) q = qmul(q, turnBy(0, -Math.PI / 2));
    if (s.flat === 3) q = qmul(q, turnBy(2, Math.PI / 2));
    q = qmul(turnBy(1, b.front ? Math.PI : 0), q);
    const out = b.front ? -1 : 1, x = (b.X0 + b.X1) / 2 + out * s.c[0] * (0.9 + r() * 0.3) + (r() - 0.5) * 0.5, z = b.wall + out * (0.7 + r() * 2.2);
    let lo = Infinity, hi = -Infinity;
    for (const m of piece.meshes) for (let i = 0; i < m.sink.pos.length; i += 3) { const y = rotate(q, m.sink.pos.slice(i, i + 3))[1]; lo = Math.min(lo, y); hi = Math.max(hi, y); }
    const key = `${Math.round(x * 2)},${Math.round(z * 2)}`, y0 = Math.max(below(x, b.Y - 0.5, z), heap.get(key) ?? -Infinity);
    heap.set(key, y0 + hi - lo);
    return { at: [x, y0 - lo + 0.005, z], q };
  }

  return {
    /** Breaks what the holes leave without support. `still`: no fall, the pieces lie. */
    check(still) {
      const out = [];
      for (const b of H.balconies) {
        if (b.broken) continue;
        const d = damage(b);
        if (d.slab >= 0.35 || d.support >= 0.5) breakOff(b, still, 0, out);
      }
      return out;
    },
    clear() {
      heap.clear();
      for (const b of H.balconies) b.broken = false;
    },
    write(f, pack) {
      const meshes = (list) => list.map((m) => ({ material: m.material, ...m.sink.write(pack) }));
      const { b } = f, P = partsOf(b);
      return {
        house: H.id, index: b.i, delay: f.delay, tip: f.tipTo, still: f.still, spin: f.spin, at: toHouse(b, [0, 0, 0]), front: b.front, holes: f.near, meshes: meshes(f.meshes),
        bodies: [[P.slab, 2400], [P.support, 2400], [[P.x0, P.x1, 0.26, 1.315, P.D - 0.025, P.D + 0.025], 600], [[P.x0 - 0.025, P.x0 + 0.025, 0.34, 1.315, 0, P.D], 300], [[P.x1 - 0.025, P.x1 + 0.025, 0.34, 1.315, 0, P.D], 300]],
        depth: P.D, pieces: f.pieces.map((p) => ({ ...p, meshes: meshes(p.meshes) })),
      };
    },
  };
}
