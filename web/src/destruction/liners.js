// The broken edge of a hole: the thickness of the walls (rings of a tube, or a crater in the wall) and of the slabs, and the
// rods of the reinforcement. One mesh for each material holds the edges of some holes (a page), so that a new hole sends only
// the last page.
import { edgeJag as jag, rng } from './noise.js';
import { Sink } from './sink.js';
import { vertexCode } from './plans.js';

const RING = 24, REBAR_R = 0.0065, REBAR_SIDES = 4;
const PAGE_HOLES = 10;
const QUAD = [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]];
const rebarStep = (R) => (R > 2 ? 0.4 : 0.25);      // a C4 hole shows a coarser mesh: fewer rods, same look
// the free length along the rod line: the chord of the hole (the rod reaches at most 45% across it)
const chord = (h) => Math.max(0, h) * 0.9;

const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const unit = (v) => { const l = Math.hypot(...v) || 1; return [v[0] / l, v[1] / l, v[2] / l]; };
const along = (a, d, t) => [a[0] + d[0] * t, a[1] + d[1] * t, a[2] + d[2] * t];

// a triangle with a flat normal that looks to the point `to`
function facing(sink, A, B, C, to, uvOf, code) {
  let n = cross([B[0] - A[0], B[1] - A[1], B[2] - A[2]], [C[0] - A[0], C[1] - A[1], C[2] - A[2]]);
  const len = Math.hypot(...n);
  if (len < 1e-7) return;
  n = n.map((v) => v / len);
  if (n[0] * (to[0] - A[0]) + n[1] * (to[1] - A[1]) + n[2] * (to[2] - A[2]) < 0) { [B, C] = [C, B]; n = n.map((v) => -v); }
  sink.tri(A, B, C, n, uvOf(A), uvOf(B), uvOf(C), [code]);
}
function strips(rings, tri) {
  for (let s = 0; s + 1 < rings.length; s++) for (let k = 0; k < RING; k++) {
    const r0 = rings[s], r1 = rings[s + 1], k1 = (k + 1) % RING;
    tri(r0[k], r0[k1], r1[k1]);
    tri(r0[k], r1[k1], r1[k]);
  }
}

/** The tube of a rod line `P` into `sink`. */
export function tube(P, sink, more) {
  for (let i = 0; i + 1 < P.length; i++) {
    const t = unit([P[i + 1][0] - P[i][0], P[i + 1][1] - P[i][1], P[i + 1][2] - P[i][2]]);
    const x = unit(cross(t, Math.abs(t[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0])), y = cross(t, x);
    for (let k = 0; k < REBAR_SIDES; k++) {
      const c = QUAD.map(([dj, dk]) => {
        const ang = ((k + dk) / REBAR_SIDES) * Math.PI * 2, n = [0, 1, 2].map((q) => x[q] * Math.cos(ang) + y[q] * Math.sin(ang));
        return { p: along(P[i + dj], n, REBAR_R), n, uv: [(k + dk) / REBAR_SIDES, (i + dj) * 0.1] };
      });
      for (const q of [0, 3]) sink.tri(c[q].p, c[q + 1].p, c[q + 2].p, [c[q].n, c[q + 1].n, c[q + 2].n], c[q].uv, c[q + 1].uv, c[q + 2].uv, more);
    }
  }
}

/** @param {object} H a house of index.js: plan, slabCut, sdf, boxSdf */
export function createLiners(H) {
  const { plan, slabCut } = H, pages = [];
  const slabs = plan.slabs.map((s) => ({ ...s }));
  for (const b of H.balconies) slabs.push({ x0: b.X0, x1: b.X1, z0: b.Z0, z1: b.Z1, yt: b.Y - 0.04, yb: b.Y - 0.14, stair: false, balcony: b });
  const codeOf = (cell) => vertexCode(1, plan.baseOf(cell));
  /** The page of a material that takes the next hole. */
  function page(material) {
    let p = pages.findLast((q) => q.material === material);
    if (!p || p.holes >= PAGE_HOLES) pages.push(p = { id: pages.length, material, sink: new Sink(1, true), rods: [], holes: 0, dirty: false });
    return p;
  }

  // one wall x one hole: rings through the thickness, from the face near the centre to the far face (tube), or to the end of
  // the sphere inside the wall (crater)
  function wall(w, cx, cy, cz, R) {
    const dx = cx - w.x0, dz = cz - w.z0, cu = dx * w.ux + dz * w.uz, cw = dx * w.nx + dz * w.nz;
    const half = w.t / 2, rise = w.rise ?? 0;      // the top of a wall under a sloping roof
    if (Math.abs(cw) - half >= R - 0.05 || cu < -R || cu > w.len + R || cy < w.yb - R || cy > w.yt + Math.max(0, rise * w.len) + R) return;
    const side = cw >= 0 ? 1 : -1, wNear = side * half, wFar = -wNear, through = Math.abs(wFar - cw) < R - 0.08, depths = [];
    if (through) for (let s = 0; s <= 3; s++) depths.push(wNear + (wFar - wNear) * s / 3);
    else {
      const wEnd = cw - side * (R - 0.02);
      for (let s = 0; s <= 4; s++) depths.push(wNear + (wEnd - wNear) * Math.sin((s / 4) * Math.PI / 2));
    }
    const rings = depths.map((wd, s) => Array.from({ length: RING }, (_, k) => {
      const a = (k / RING) * Math.PI * 2, ca = Math.cos(a), sa = Math.sin(a), dw = wd - cw;
      let r = 0;
      if (through || s < depths.length - 1) {
        r = Math.sqrt(Math.max(0, R * R - dw * dw));
        for (let it = 0; it < 3; it++) {
          const u = cu + r * ca, re = R - jag(w.x0 + w.ux * u + w.nx * wd, cy + r * sa, w.z0 + w.uz * u + w.nz * wd);
          r = Math.sqrt(Math.max(0, re * re - dw * dw));
        }
      }
      const u = Math.min(w.len - 0.005, Math.max(0.005, cu + r * ca)), y = Math.min(w.yt + rise * u - 0.01, Math.max(w.yb + 0.01, cy + r * sa));
      return [w.x0 + w.ux * u + w.nx * wd, y, w.z0 + w.uz * u + w.nz * wd, a * R, wd];
    }));
    const p = page(w.brick ? 'brick' : w.wood && plan.wood ? 'wood' : 'concrete'), axisX = w.x0 + w.ux * cu, axisZ = w.z0 + w.uz * cu, code = codeOf(w.cell);
    p.used = p.dirty = true;
    strips(rings, (A, B, C) => facing(p.sink, A, B, C, [axisX + w.nx * A[4], cy, axisZ + w.nz * A[4]], (P) => [P[3] * 0.5, P[4] * 0.5 + P[1] * 0.5], code));
  }

  // a point of a slab that has no liner and no rod: in a stair hall, or in a rectangle that has its slab already
  const slabOff = (sl, x, z) => (sl.stair && plan.inStair(x, (sl.yt + sl.yb) / 2, z)) || (sl.skip !== undefined && sl.skip.some((r) => x > r[0] && x < r[2] && z > r[1] && z < r[3]));

  // one slab x one hole. `sl.frame` (the roof of a garage): the rectangle is in a turned frame (x along t, z to its left hand),
  // and the slab goes up by `rise` for each metre of z
  function slab(sl, gx, gy, gz, R, sink = null) {
    const Re = R + slabCut, fr = sl.frame, rise = fr ? fr.rise : 0;
    const cx = fr ? (gx - fr.x) * fr.tx + (gz - fr.z) * fr.tz : gx, cz = fr ? (gx - fr.x) * fr.tz - (gz - fr.z) * fr.tx : gz, cy = gy - rise * cz;
    if (Re <= 0.1 || cx < sl.x0 - Re || cx > sl.x1 + Re || cz < sl.z0 - Re || cz > sl.z1 + Re) return;
    if ((cy > sl.yt ? cy - sl.yt : cy < sl.yb ? sl.yb - cy : 0) >= Re - 0.05) return;
    const side = cy >= (sl.yt + sl.yb) / 2 ? 1 : -1, near = side > 0 ? sl.yt : sl.yb, far = side > 0 ? sl.yb : sl.yt, through = Math.abs(far - cy) < Re - 0.08, depths = [];
    const place = (x, y, z) => (fr ? [fr.x + x * fr.tx + z * fr.tz, y + rise * z, fr.z + x * fr.tz - z * fr.tx] : [x, y, z]);
    if (through) for (let s = 0; s <= 2; s++) depths.push(near + (far - near) * s / 2);
    else {
      const end = cy - side * (Re - 0.02);
      for (let s = 0; s <= 3; s++) depths.push(near + (end - near) * Math.sin((s / 3) * Math.PI / 2));
    }
    const rings = depths.map((y, s) => Array.from({ length: RING }, (_, k) => {
      const a = (k / RING) * Math.PI * 2, ca = Math.cos(a), sa = Math.sin(a), dy = y - cy;
      let r = 0;
      if (through || s < depths.length - 1) {
        r = Math.sqrt(Math.max(0, Re * Re - dy * dy));
        for (let it = 0; it < 3; it++) {
          const re = Re - jag(...place(cx + r * ca, y, cz + r * sa)), h = dy + rise * r * sa;
          r = Math.sqrt(Math.max(0, re * re - h * h));
        }
      }
      const x = Math.min(sl.x1 - 0.005, Math.max(sl.x0 + 0.005, cx + r * ca)), z = Math.min(sl.z1 - 0.005, Math.max(sl.z0 + 0.005, cz + r * sa));
      return [...place(x, y, z), a * Re, y, slabOff(sl, x, z)];
    }));
    let to = sink;
    if (!to) { const p = page('slab'); p.used = p.dirty = true; to = p.sink; }
    const code = codeOf(plan.cellAt(gx, (sl.yt + sl.yb) / 2, gz));
    strips(rings, (A, B, C) => { if (!A[5] && !B[5] && !C[5]) facing(to, A, B, C, [gx, gy, gz], (P) => [P[3] * 0.5, P[4] * 0.5], code); });
  }

  // ---------------------------------------------------------------- the rods
  // A rod starts in the material at the jagged edge of a hole and sticks into the hole, bent by the blast and by its own
  // weight. It goes away when a later hole takes its base, or with its balcony.
  /** `B` base on the edge, `d` direction into the hole, `bend` the push of the blast, `maxLen` the free room. */
  function addRod(r, B, d, bend, maxLen, depth, anchor = false) {
    const L = Math.min(maxLen, 0.1 + r() ** 1.4 * 0.55);
    if (L < 0.06) return;
    // from 5 cm inside the material: three segments, each bent more
    const n = 3, seg = (L + 0.05) / n, k = 0.25 + r() * 0.6;
    let dir = d, at = along(B, d, -0.05);
    const pts = [at];
    for (let s = 0; s < n; s++) {
      if (s) {
        const push = k * (0.5 + s * 0.5);
        dir = unit([dir[0] + bend[0] * push + (r() - 0.5) * 0.3, dir[1] + bend[1] * push + (r() - 0.5) * 0.3, dir[2] + bend[2] * push + (r() - 0.5) * 0.3]);
      }
      at = along(at, dir, seg);
      pts.push(at);
    }
    const p = page('rebar');
    p.rods.push({ pts, base: B, depth, anchor });
    p.used = p.dirty = true;
  }
  /** A rod whose base a later hole or a broken-off balcony took (the anchors of a balcony stay in the facade). */
  const rodGone = ({ base: [x, y, z], depth, anchor }) => H.sdf(x, y, z) + jag(x, y, z) < depth - 0.1 || (!anchor && H.boxSdf(x, y, z) < 0.02);

  // walls of 14 cm and more: one mesh of bars in the middle plane, horizontal and vertical
  function wallRods(w, cx, cy, cz, R, r) {
    if (w.t < 0.14) return;
    const dx = cx - w.x0, dz = cz - w.z0, cu = dx * w.ux + dz * w.uz, cw = dx * w.nx + dz * w.nz;
    if (Math.abs(cw) >= R - 0.1 || cu < -R || cu > w.len + R || cy < w.yb - R || cy > w.yt + R) return;
    const rc = Math.sqrt(R * R - cw * cw), away = Math.abs(cw) < 0.02 ? (r() < 0.5 ? 1 : -1) : -Math.sign(cw), bend = [w.nx * away, -0.7, w.nz * away];
    const at = (u, y) => [w.x0 + w.ux * u, y, w.z0 + w.uz * u];
    // edge distance from the centre along a line, with the jagged edge of the shaders
    const edge = (u0, y0, du, dy, h) => {
      let t = h;
      for (let it = 0; it < 3; it++) {
        const re = R - jag(...at(u0 + du * t, y0 + dy * t));
        t = Math.sqrt(Math.max(0, re * re - cw * cw - (du ? (y0 - cy) ** 2 : (u0 - cu) ** 2)));
      }
      return t;
    };
    const st = rebarStep(R);
    for (let y = Math.ceil(Math.max(w.yb + 0.08, cy - rc) / st) * st; y < Math.min(w.yt - 0.08, cy + rc); y += st) for (const sg of [-1, 1]) {
      const h = edge(cu, y, sg, 0, Math.sqrt(Math.max(0, rc * rc - (y - cy) ** 2))), u = cu + sg * h;
      if (u < 0.05 || u > w.len - 0.05 || h < 0.05) continue;
      addRod(r, at(u, y), [-sg * w.ux, 0, -sg * w.uz], bend, chord(h), 0);
    }
    for (let u = Math.ceil(Math.max(0.05, cu - rc) / st) * st; u < Math.min(w.len - 0.05, cu + rc); u += st) for (const sg of [-1, 1]) {
      const h = edge(u, cy, 0, sg, Math.sqrt(Math.max(0, rc * rc - (u - cu) ** 2))), y = cy + sg * h;
      if (y < w.yb + 0.03 || y > w.yt - 0.03 || h < 0.05) continue;
      addRod(r, at(u, y), [0, -sg, 0], bend, chord(h), 0);
    }
  }

  // slabs: one mesh of bars in the middle plane, along x and along z
  function slabRods(sl, cx, cy, cz, R, r) {
    const Re = R + slabCut, ym = (sl.yt + sl.yb) / 2, dy = ym - cy;
    if (Re <= 0.1 || Math.abs(dy) >= Re - 0.05 || cx < sl.x0 - Re || cx > sl.x1 + Re || cz < sl.z0 - Re || cz > sl.z1 + Re) return;
    const rc = Math.sqrt(Re * Re - dy * dy), bend = [0, cy > ym ? -1.1 : 0.2, 0];
    const edge = (x0, z0, dx, dz, h) => {
      let t = h;
      for (let it = 0; it < 3; it++) {
        const re = Re - jag(x0 + dx * t, ym, z0 + dz * t);
        t = Math.sqrt(Math.max(0, re * re - dy * dy - (dx ? (z0 - cz) ** 2 : (x0 - cx) ** 2)));
      }
      return t;
    };
    const ok = (x, z) => x > sl.x0 + 0.04 && x < sl.x1 - 0.04 && z > sl.z0 + 0.04 && z < sl.z1 - 0.04 && !slabOff(sl, x, z), st = rebarStep(R);
    for (let z = Math.ceil(Math.max(sl.z0, cz - rc) / st) * st; z < Math.min(sl.z1, cz + rc); z += st) for (const sg of [-1, 1]) {
      const h = edge(cx, z, sg, 0, Math.sqrt(Math.max(0, rc * rc - (z - cz) ** 2))), x = cx + sg * h;
      if (h >= 0.05 && ok(x, z)) addRod(r, [x, ym, z], [-sg, 0, 0], bend, chord(h), slabCut);
    }
    for (let x = Math.ceil(Math.max(sl.x0, cx - rc) / st) * st; x < Math.min(sl.x1, cx + rc); x += st) for (const sg of [-1, 1]) {
      const h = edge(x, cz, 0, sg, Math.sqrt(Math.max(0, rc * rc - (x - cx) ** 2))), z = cz + sg * h;
      if (h >= 0.05 && ok(x, z)) addRod(r, [x, ym, z], [0, 0, -sg], bend, chord(h), slabCut);
    }
  }

  return {
    slabs, slab, addRod, rodGone,
    rods: () => pages.flatMap((p) => p.rods),
    /** The edges of one hole (frame of the house). */
    add(cx, cy, cz, R) {
      for (const w of plan.walls) wall(w, cx, cy, cz, R);
      for (const sl of slabs) if (!sl.balcony?.broken) slab(sl, cx, cy, cz, R);
      if (plan.rebar !== false) {
        const r = rng(Math.round(cx * 131 + cy * 17 + cz * 7 + R * 1000));
        for (const w of plan.walls) wallRods(w, cx, cy, cz, R, r);
        for (const sl of slabs) if (!sl.balcony?.broken) slabRods(sl, cx, cy, cz, R, r);
      }
      for (const p of pages) if (p.used) { p.used = false; p.holes++; }
    },
    clear() { pages.length = 0; },
    /** The pages that changed: [{ id, material, mesh }]. */
    take(pack) {
      const out = [];
      for (const p of pages) {
        if (p.material === 'rebar') {
          const keep = p.rods.filter((rod) => !rodGone(rod));
          if (keep.length === p.rods.length && !p.dirty) continue;
          p.rods = keep;
          p.sink = new Sink();
          for (const rod of keep) tube(rod.pts, p.sink, [0]);
        } else if (!p.dirty) continue;
        p.dirty = false;
        out.push({ id: p.id, material: p.material, count: p.sink.count, mesh: p.sink.write(pack) });
      }
      return out;
    },
  };
}
