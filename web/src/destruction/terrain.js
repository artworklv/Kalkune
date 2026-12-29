// Craters, and the soil under the ground, on the site and in the whole territory (terrain.js of the old game).
//
// The ground has the heights of the laser scan: the base ground (`ground` of k16_meta.json on the site, the height field of each
// loaded tile outside it). A blast near the ground lowers a height map: a bowl, its size by the kind of the ground (ground.js).
// Soft ground rises in a rim; a hard cover (asphalt, setts, slabs) breaks with a ragged edge. A blast under the surface (a
// basement wall) blows out a pit down to it. Every client applies the same list in the same order, so all clients agree; a blast
// at the bottom of a crater makes it deeper.
//
// The map is a store of squares of 4 m, made where a crater comes; the height and the kind of the ground in a square come from
// the drawn triangles. The shaders get it in pages of 16 m (`page`), the physics as the faces of each square (`soil`).
//
// Each house of the site has its wall rule in its own frame: the rectangles of its outer wall faces, its street level and the
// footing of its basement walls. All other buildings are `blocks`: no crater under them, a slope of loose earth down from their
// foot.
import { GROUNDS, PIT, SITE_RECT, SOIL } from './ground.js';
import { valueNoise } from './noise.js';
import { LOW_UP } from './solid.js';

const X0 = -100, Z0 = -92, CELL = 0.25;       // the corner of the squares everywhere; the size of a texel
const TILE = 16, SIDE = CELL * TILE;          // texels per side of a square: 4 m
/** Texels per side of a page, and with one texel of its neighbours round it (game/world/holes.gdshaderinc). */
export const PAGE = 64, PAGE_W = PAGE + 2;
const BLOCK_GAP = 0.3;                        // the ground stays this near to a building without a basement here
const BROKEN = 0.1;                           // a hard cover is gone where the ground lies this much lower
const DEEPEST = 6;                            // metres below the base ground
const CHANGED = 0.003;                        // metres
// The map changes this far into the outer walls (hidden), so that a pit meets the wall face: all 4 texels round a point at the
// wall face must change, also at a wall that is not parallel to the map (the diagonal of a texel).
const IN_WALL = 0.36;
const IN_MESH = 0.18;                         // the crater mesh has the cells this far in a house (the shader cuts it at the wall face)
const RIM_MAX = 0.6;                          // highest rim above the ground
// The hole of a burrow of the dead, `r` = its radius on the server (0.7, a boss 1.4). It is a little wider and deeper than what is
// seen of it: game/zombies/burrow.gdshader draws the soil in it, and a player walks out of it as out of a crater.
const pitOf = (r) => ({ A: 0.3 + r, D: 0.4 + 0.27 * r });

const f32 = new Float32Array(1), u32 = new Uint32Array(f32.buffer);
/** A number as a half float. */
export function half(v) {
  f32[0] = v;
  const b = u32[0], sign = (b >>> 16) & 0x8000, e = ((b >>> 23) & 255) - 112;
  if (e <= 0) return sign;
  return e >= 31 ? sign | 0x7bff : sign | (e << 10) | ((b >>> 13) & 1023);
}
const NONE = half(-1000);                     // the base ground where the map has no square

const smooth = (a, b, x) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)));
  return t * t * (3 - 2 * t);
};

// ---------------------------------------------------------------- the footprint of a house in its frame
// `h` = { x, y, z, cos, sin, turned, plan }: the frame (houses.js); the plan gives the rectangles of the outer wall faces, the
// street level and the footing of the basement walls (heights in the frame of the house).
function makeSite(h, id) {
  const rects = h.plan.out;
  // the outline: the parts of each rectangle edge that are not inside another rectangle. An edge goes a -> b with
  // the house on its left hand; (nx, nz) = the normal into the house.
  const edges = [];
  for (const [i, [x0, z0, x1, z1]] of rects.entries()) {
    for (const [fix, lo, hi, alongX, nx, nz] of [[z0, x0, x1, true, 0, 1], [z1, x0, x1, true, 0, -1], [x0, z0, z1, false, 1, 0], [x1, z0, z1, false, -1, 0]]) {
      let free = [[lo, hi]];
      const probe = fix - (alongX ? nz : nx) * 0.02;      // just outside this edge
      for (const [j, r] of rects.entries()) {
        if (j === i) continue;
        const [c0, c1, a0, a1] = alongX ? [r[1], r[3], r[0], r[2]] : [r[0], r[2], r[1], r[3]];
        if (probe <= c0 || probe >= c1) continue;
        free = free.flatMap(([p, q]) => [[p, Math.min(q, a0)], [Math.max(p, a1), q]].filter(([u, v]) => v - u > 1e-3));
      }
      for (const [p, q] of free) {
        const a = alongX ? [p, fix] : [fix, p], b = alongX ? [q, fix] : [fix, q];
        const flip = alongX ? nz < 0 : nx > 0;
        edges.push(flip ? { ax: b[0], az: b[1], bx: a[0], bz: a[1], nx, nz } : { ax: a[0], az: a[1], bx: b[0], bz: b[1], nx, nz });
      }
    }
  }
  const s = {
    id, x: h.x, y: h.y, z: h.z, cos: h.cos, sin: h.sin, turned: h.turned, rects, edges,
    // game heights
    ground: h.plan.ground + h.y, footing: h.plan.footing + h.y,
    gb: null,
  };
  // bounds in game coordinates
  const b = [Infinity, Infinity, -Infinity, -Infinity];
  for (const [x0, z0, x1, z1] of rects) {
    for (const [x, z] of [[x0, z0], [x1, z0], [x0, z1], [x1, z1]]) {
      const gx = s.x + x * s.cos + z * s.sin, gz = s.z - x * s.sin + z * s.cos;
      b[0] = Math.min(b[0], gx); b[1] = Math.min(b[1], gz); b[2] = Math.max(b[2], gx); b[3] = Math.max(b[3], gz);
    }
  }
  s.gb = b;
  return s;
}
// game point -> the frame of the house: _l
const _l = [0, 0];
function toLocal(s, x, z) {
  if (!s.turned) { _l[0] = x; _l[1] = z; return _l; }
  const dx = x - s.x, dz = z - s.z;
  _l[0] = dx * s.cos - dz * s.sin;
  _l[1] = dx * s.sin + dz * s.cos;
  return _l;
}
const gameX = (s, x, z) => s.x + x * s.cos + z * s.sin;
const gameZ = (s, x, z) => s.z - x * s.sin + z * s.cos;
const siteNear = (s, x0, z0, x1, z1) => x1 > s.gb[0] && x0 < s.gb[2] && z1 > s.gb[1] && z0 < s.gb[3];
function inSite(s, x, z) {
  for (const r of s.rects) if (x > r[0] && x < r[2] && z > r[1] && z < r[3]) return true;
  return false;
}
// distance of the frame point (x, z) to the outline of the house; `_edge.e` = the nearest edge, (fx, fz) = the nearest
// point of it
const _edge = { e: null, fx: 0, fz: 0 };
function edgeDist(s, x, z) {
  let best = Infinity;
  for (const e of s.edges) {
    const ux = e.bx - e.ax, uz = e.bz - e.az;
    const t = Math.min(1, Math.max(0, ((x - e.ax) * ux + (z - e.az) * uz) / (ux * ux + uz * uz)));
    const fx = e.ax + ux * t, fz = e.az + uz * t;
    const d = (x - fx) * (x - fx) + (z - fz) * (z - fz);
    if (d < best) { best = d; _edge.e = e; _edge.fx = fx; _edge.fz = fz; }
  }
  return Math.sqrt(best);
}

/**
 * @param {object[]} houses   houses.js
 * @param {{x0: number, z0: number, cell: number, nx: number, nz: number, h: number[]}} ground   the base ground (k16_meta.json
 *   `ground`): game heights in mm on a grid, one row of nx values for each z
 * @param {object[]} grids    more grids of the site for points outside `ground` (`unit: 'm'`: heights in metres)
 */
export function createTerrain({ houses, ground, grids = [] }) {
  const sites = houses.filter((h) => !h.plan.rows).map((h) => makeSite(h, h.id));      // not the garages and the quarter: `blocks`
  // the base ground: bilinear between the grid nodes, clamped at the edges (the server samples it in the same way)
  const gh = Float64Array.from(ground.h, (v) => v / 1000);
  const more = grids.map((g) => ({ g, ofSite: true, h: g.unit === 'm' ? g.h : Float64Array.from(g.h, (v) => v / 1000) }));
  /** Adds the height field of a tile of the territory (`h` in metres). */
  function addGrid(g) {
    more.push({ g, ofSite: false, h: g.h });
  }
  function removeGrid(g) {
    const i = more.findIndex((m) => m.g === g);
    if (i >= 0) more.splice(i, 1);
  }
  // a grid of the site can reach out of it: there the tiles know the ground
  const inRect = (x, z) => x >= SITE_RECT[0] && x <= SITE_RECT[2] && z >= SITE_RECT[1] && z <= SITE_RECT[3];
  const covers = (g, x, z) => x >= g.x0 && x <= g.x0 + (g.nx - 1) * g.cell && z >= g.z0 && z <= g.z0 + (g.nz - 1) * g.cell;
  function bilinear(g, h, x, z) {
    const fx = Math.min(g.nx - 1.000001, Math.max(0, (x - g.x0) / g.cell));
    const fz = Math.min(g.nz - 1.000001, Math.max(0, (z - g.z0) / g.cell));
    const i = Math.floor(fx), k = Math.floor(fz), tx = fx - i, tz = fz - k, a = k * g.nx + i;
    return (h[a] * (1 - tx) + h[a + 1] * tx) * (1 - tz) + (h[a + g.nx] * (1 - tx) + h[a + g.nx + 1] * tx) * tz;
  }
  /** Height of the base ground (the yard without craters) at (x, z). */
  function baseY(x, z) {
    if (!covers(ground, x, z)) {
      const onSite = inRect(x, z);
      for (const m of more) {
        if (m.ofSite !== onSite || !covers(m.g, x, z)) continue;
        const y = bilinear(m.g, m.h, x, z);
        if (y === y) return y;          // a tile node inside the site rectangle is NaN: the next grid
      }
    }
    return bilinear(ground, gh, x, z);
  }
  /** The ground is known at (x, z): on the site, and in the tiles that are loaded. */
  function known(x, z) {
    if (covers(ground, x, z)) return true;
    const onSite = inRect(x, z);
    for (const m of more) if (m.ofSite === onSite && covers(m.g, x, z)) { const y = bilinear(m.g, m.h, x, z); if (y === y) return true; }
    return false;
  }

  /** How far a blast of radius `r` can change the ground (m), with the squares that it needs. */
  const reachOf = (r) => 2.6 * r + 1.5;
  /** The ground is known in the whole reach of a blast. */
  function knownRound(x, z, r) {
    const R = reachOf(r);
    for (const a of [-R, 0, R]) for (const b of [-R, 0, R]) if (!known(x + a, z + b)) return false;
    return true;
  }

  // ---------------------------------------------------------------- the squares: `i`, `k` = texels from (X0, Z0), also below 0
  const store = new Map();
  const keyOf = (ti, tk) => (tk + 32768) * 65536 + ti + 32768;
  const squareAt = (i, k) => store.get(keyOf(i >> 4, k >> 4));
  let triangles = null;      // (x0, z0, x1, z1, fn): the drawn ground (solid.js `ground`)
  const news = new Set();    // the squares that changed since `take`
  function makeSquare(ti, tk) {
    const key = keyOf(ti, tk), old = store.get(key);
    if (old) return old;
    const n = TILE * TILE;
    const s = { ti, tk, base: new Float32Array(n), dh: new Float32Array(n), dirt: new Float32Array(n), gone: new Float32Array(n), kind: new Uint8Array(n), dug: false };
    const x0 = X0 + ti * SIDE, z0 = Z0 + tk * SIDE;
    for (let k = 0; k < TILE; k++) for (let i = 0; i < TILE; i++) s.base[k * TILE + i] = baseY(x0 + (i + 0.5) * CELL, z0 + (k + 0.5) * CELL);
    store.set(key, s);
    news.add(s);
    // the drawn ground: its relief, its curbs, its material
    if (!triangles) return s;
    const near0 = s.base.slice(), found = new Uint8Array(n);
    triangles(x0, z0, x0 + SIDE, z0 + SIDE, (pa, pb, pc, kind) => {
      const a = { x: pa[0], y: pa[1], z: pa[2] }, b = { x: pb[0], y: pb[1], z: pb[2] }, c = { x: pc[0], y: pc[1], z: pc[2] };
      const d = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z);
      if (Math.abs(d) < 1e-9) return;
      const i0 = Math.max(0, Math.ceil((Math.min(a.x, b.x, c.x) - x0) / CELL - 0.5)), i1 = Math.min(TILE - 1, Math.floor((Math.max(a.x, b.x, c.x) - x0) / CELL - 0.5));
      const k0 = Math.max(0, Math.ceil((Math.min(a.z, b.z, c.z) - z0) / CELL - 0.5)), k1 = Math.min(TILE - 1, Math.floor((Math.max(a.z, b.z, c.z) - z0) / CELL - 0.5));
      for (let k = k0; k <= k1; k++) for (let i = i0; i <= i1; i++) {
        const x = x0 + (i + 0.5) * CELL, z = z0 + (k + 0.5) * CELL;
        const u = ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d, v = ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d;
        if (u < -1e-4 || v < -1e-4 || u + v > 1.0001) continue;
        const y = u * a.y + v * b.y + (1 - u - v) * c.y, q = k * TILE + i;
        if (Math.abs(y - near0[q]) > 0.6 || (found[q] && y <= s.base[q])) continue;      // a deck, a floor
        found[q] = 1;
        s.base[q] = y;
        s.kind[q] = kind;
      }
    });
    return s;
  }
  /** The value of a map (`base`, `dh`, `gone`) at a texel; without a square the base ground, else 0. */
  function texel(name, i, k) {
    const s = squareAt(i, k);
    return s ? s[name][(k & 15) * TILE + (i & 15)] : name === 'base' ? baseY(X0 + (i + 0.5) * CELL, Z0 + (k + 0.5) * CELL) : 0;
  }

  const craters = [];
  const burrows = new Map();      // id -> { at, r, box, i0, i1, k0, k1 }
  const whole = () => craters.length + burrows.size === 0;
  // the changed squares: their box in squares
  const dugBox = { i0: Infinity, i1: -Infinity, k0: Infinity, k1: -Infinity };

  // ---------------------------------------------------------------- map queries (the same filter as the GPU)
  function sample(name, x, z) {
    const fx = (x - X0) / CELL - 0.5, fz = (z - Z0) / CELL - 0.5;
    const i = Math.floor(fx), k = Math.floor(fz), tx = fx - i, tz = fz - k;
    return (texel(name, i, k) * (1 - tx) + texel(name, i + 1, k) * tx) * (1 - tz) + (texel(name, i, k + 1) * (1 - tx) + texel(name, i + 1, k + 1) * tx) * tz;
  }
  const squareOf = (x, z) => store.get(keyOf(Math.floor((x - X0) / SIDE), Math.floor((z - Z0) / SIDE)));
  /** Height of the ground at (x, z). */
  const surfaceY = (x, z) => (!whole() && squareOf(x, z) ? sample('base', x, z) + sample('dh', x, z) : baseY(x, z));
  /** The base ground at (x, z), in a square of the map with the relief of the drawn ground. */
  const groundAt = (x, z) => (squareOf(x, z) ? sample('base', x, z) : baseY(x, z));
  /** The ground at (x, z) changed: the low site faces there are gone. */
  const dugAt = (x, z) => !whole() && !!squareOf(x, z)?.dug && sample('gone', x, z) > 0.5;
  /** Some changed tile touches the xz box. */
  function near(x0, z0, x1, z1) {
    if (whole()) return false;
    const i0 = Math.max(dugBox.i0, Math.floor((x0 - X0) / SIDE)), i1 = Math.min(dugBox.i1, Math.floor((x1 - X0) / SIDE));
    const k0 = Math.max(dugBox.k0, Math.floor((z0 - Z0) / SIDE)), k1 = Math.min(dugBox.k1, Math.floor((z1 - Z0) / SIDE));
    for (let k = k0; k <= k1; k++) for (let i = i0; i <= i1; i++) if (store.get(keyOf(i, k))?.dug) return true;
    return false;
  }

  /** How much of a rectangle is changed ground (the threshold of `dugAt`): 0 = nothing, 1 = all, else 0.5. */
  function goneIn(x0, z0, x1, z1) {
    if (!near(x0 - CELL, z0 - CELL, x1 + CELL, z1 + CELL)) return 0;
    const i0 = Math.floor((x0 - X0) / CELL - 0.5), i1 = Math.ceil((x1 - X0) / CELL - 0.5), k0 = Math.floor((z0 - Z0) / CELL - 0.5), k1 = Math.ceil((z1 - Z0) / CELL - 0.5);
    if ((i1 - i0) * (k1 - k0) > 4096) return 0.5;
    let some = false, all = true;
    for (let k = k0; k <= k1; k++) for (let i = i0; i <= i1; i++) {
      if (texel('gone', i, k) > 0.5) some = true; else all = false;
      if (some && !all) return 0.5;
    }
    return some ? 1 : 0;
  }

  // ---------------------------------------------------------------- the other buildings
  const blocks = new Map(), BLOCK = 32;      // a cell of 32 m -> its rings [x, z, x, z, ...]
  /** Buildings without a wall rule: rings of game points. */
  function addBlocks(rings) {
    for (const ring of rings) {
      let x0 = Infinity, z0 = Infinity, x1 = -Infinity, z1 = -Infinity;
      for (let q = 0; q < ring.length; q += 2) { x0 = Math.min(x0, ring[q]); x1 = Math.max(x1, ring[q]); z0 = Math.min(z0, ring[q + 1]); z1 = Math.max(z1, ring[q + 1]); }
      for (let i = Math.floor((x0 - 8) / BLOCK); i <= Math.floor((x1 + 8) / BLOCK); i++) for (let k = Math.floor((z0 - 8) / BLOCK); k <= Math.floor((z1 + 8) / BLOCK); k++) {
        const c = `${i},${k}`;
        if (!blocks.has(c)) blocks.set(c, []);
        blocks.get(c).push(ring);
      }
    }
  }
  /** How deep (x, z) is in a building of `addBlocks` (< 0: this far outside, down to -8 m). */
  function blockDepth(x, z) {
    let best = -8;
    for (const ring of blocks.get(`${Math.floor(x / BLOCK)},${Math.floor(z / BLOCK)}`) ?? []) {
      let d = Infinity, inside = false;
      for (let q = 0, n = ring.length, p = n - 2; q < n; p = q, q += 2) {
        const ax = ring[p], az = ring[p + 1], ux = ring[q] - ax, uz = ring[q + 1] - az;
        const t = Math.min(1, Math.max(0, ((x - ax) * ux + (z - az) * uz) / (ux * ux + uz * uz || 1)));
        d = Math.min(d, Math.hypot(x - ax - ux * t, z - az - uz * t));
        if ((az > z) !== (az + uz > z) && x < ax + ((z - az) / uz) * ux) inside = !inside;
      }
      best = Math.max(best, inside ? d : -d);
    }
    return best;
  }

  // ---------------------------------------------------------------- the houses at a game point
  // The house at (x, z) or the nearest of `list`: _at = { s, lx, lz (the point in its frame), depth (> 0: this far
  // inside its outer wall faces; < 0: outside) }. `s` is null when no house of the list is within `reach`.
  const _at = { s: null, lx: 0, lz: 0, depth: 0 };
  function houseAt(list, x, z, reach) {
    _at.s = null;
    _at.depth = -Infinity;
    for (const s of list) {
      if (!siteNear(s, x - reach, z - reach, x + reach, z + reach)) continue;
      const [lx, lz] = toLocal(s, x, z);
      const d = inSite(s, lx, lz) ? edgeDist(s, lx, lz) : -edgeDist(s, lx, lz);
      if (d > _at.depth) { _at.s = s; _at.lx = lx; _at.lz = lz; _at.depth = d; }
    }
    if (_at.s && _at.depth < -reach) _at.s = null;
    return _at;
  }
  const sitesNear = (x0, z0, x1, z1) => sites.filter((s) => siteNear(s, x0, z0, x1, z1));

  // ---------------------------------------------------------------- craters
  /** The size of the bowl of a blast of radius `r` in the ground `kind`, `above` m over it, or null: too high. */
  function bowl(r, above, kind) {
    const G = GROUNDS[kind === PIT ? SOIL : kind], A0 = 0.8 * r, B0 = 0.4 * r;
    if (above > 0.8 * B0) return null;      // the server has the same rule
    if (above >= 0) {
      const k = 1 - above / (0.8 * B0);
      return { A: A0 * (0.6 + 0.4 * k) * G.wide, D: B0 * k * G.deep };
    }
    // under the surface: the soil above the blast goes too
    return { A: A0 * G.wide - above, D: B0 * G.deep - above * 1.6 };
  }
  /** The kind of the ground at (x, z) as a blast finds it: `PIT` in a crater. */
  function kindAt(x, z) {
    const i = Math.floor((x - X0) / CELL), k = Math.floor((z - Z0) / CELL), s = makeSquare(i >> 4, k >> 4), q = (k & 15) * TILE + (i & 15);
    return s.dh[q] < -0.12 ? PIT : s.kind[q];
  }
  /** The bowl { A, D, kind } of a blast at a game point, or null: too high above the ground, or in a house. The one rule of all clients. */
  function plan(x, y, z, r) {
    // in a house: only at an outer wall below the ground (the server has the same rule, `blast_ground`)
    const at = houseAt(sites, x, z, 0);
    const inside = !!at.s && at.depth > 0;
    if (inside && (at.depth > 0.6 || y >= at.s.ground)) return null;
    if (!inside && blockDepth(x, z) > 0.6) return null;
    if (y > baseY(x, z) + 0.32 * r + 0.6) return null;      // before a square is made for it
    const kind = kindAt(x, z), s0 = inside ? at.s.ground : surfaceIn(x, z);
    const b = bowl(r, y - s0, kind);
    return b && { ...b, kind };
  }
  // Lowers the map by the bowl `b` (of `plan`) of one blast, only in the squares `only`.
  function carve(x, z, b, only = null) {
    const { A, D, kind } = b, reach = A * 2.3;
    const i0 = Math.floor((x - reach - X0) / CELL), i1 = Math.ceil((x + reach - X0) / CELL);
    const k0 = Math.floor((z - reach - Z0) / CELL), k1 = Math.ceil((z + reach - Z0) / CELL);
    for (let tk = (k0 - 2) >> 4; tk <= (k1 + 2) >> 4; tk++) for (let ti = (i0 - 2) >> 4; ti <= (i1 + 2) >> 4; ti++) makeSquare(ti, tk);
    const list = sitesNear(x - reach - 1.5, z - reach - 1.5, x + reach + 1.5, z + reach + 1.5);
    for (let k = k0; k <= k1; k++) {
      const pz = Z0 + (k + 0.5) * CELL;
      for (let i = i0; i <= i1; i++) {
        const px = X0 + (i + 0.5) * CELL;
        const dist = Math.hypot(px - x, pz - z), u = dist / A;
        if (u >= 2.3) continue;
        const s = squareAt(i, k), a = (k & 15) * TILE + (i & 15);
        if (only && !only.has(s)) continue;
        // the house at this texel: no change inside it, behind its outer walls
        let hd = Infinity, floor = -DEEPEST;
        if (list.length) {
          const h = houseAt(list, px, pz, 1.5);
          if (h.s) {
            if (h.depth > IN_WALL) continue;
            hd = Math.max(0, -h.depth);
            if (hd < 1.2) floor = h.s.footing - s.base[a];      // not lower than the footing of the basement walls
          }
        }
        const bd = -blockDepth(px, pz) - BLOCK_GAP;
        if (bd < 0) continue;
        hd = Math.min(hd, bd);
        floor = Math.max(floor, -0.2 - 1.1 * bd);
        const n = valueNoise(px * 1.4, 5, pz * 1.4), n2 = valueNoise(px * 3.3, 9, pz * 3.3);
        const hard = GROUNDS[s.kind[a]].hard && s.dh[a] > -BROKEN;
        let h = s.dh[a];
        if (u < 1) h -= D * (1 - u * u) * (0.82 + 0.36 * n);
        // no rim at a house: a raised ground at a street door would keep the player in; a hard cover does not rise
        if (!hard && u > 0.6 && u < 1.6 && hd > 1) h += Math.min(0.22, 0.12 * D) * Math.exp(-(((u - 1.02) / 0.2) ** 2)) * (0.6 + 0.8 * n2);
        s.dh[a] = Math.max(Math.min(floor, s.dh[a]), h);
        // thrown soil: all over the rim (the edge of the changed ground is covered), patchy further out; on a hard cover
        // patches from its broken edge on
        const thrown = hard ? 0.72 * smooth(2.2 * A, 0.95 * A, dist) * (0.3 + 0.7 * n2)
          : smooth(1.6 * A + Math.min(1.1 * A, 2.2), 1.6 * A, dist) * (u < 1.7 ? 1 : 0.55 + 0.45 * n2);
        s.dirt[a] = Math.max(s.dirt[a], thrown);
      }
    }
    return { i0, i1, k0, k1, A, D, kind };
  }
  // The hole of a burrow: as deep as its bowl, or as what is there and is deeper. No rim: the soil that is drawn over it has one.
  function sink(x, z, r, only = null) {
    const { A, D } = pitOf(r), i0 = Math.floor((x - A - X0) / CELL), i1 = Math.ceil((x + A - X0) / CELL), k0 = Math.floor((z - A - Z0) / CELL), k1 = Math.ceil((z + A - Z0) / CELL);
    for (let tk = (k0 - 2) >> 4; tk <= (k1 + 2) >> 4; tk++) for (let ti = (i0 - 2) >> 4; ti <= (i1 + 2) >> 4; ti++) makeSquare(ti, tk);
    for (let k = k0; k <= k1; k++) for (let i = i0; i <= i1; i++) {
      const px = X0 + (i + 0.5) * CELL, pz = Z0 + (k + 0.5) * CELL, u = Math.hypot(px - x, pz - z) / A, s = squareAt(i, k);
      if (u >= 1 || (only && !only.has(s)) || blockDepth(px, pz) > -BLOCK_GAP) continue;
      const a = (k & 15) * TILE + (i & 15);
      s.dh[a] = Math.min(s.dh[a], -D * (1 - u * u));
      s.dirt[a] = 1;
    }
    return { i0, i1, k0, k1 };
  }
  const boxOf = (b) => [X0 + b.i0 * CELL, Z0 + b.k0 * CELL, X0 + b.i1 * CELL, Z0 + b.k1 * CELL];
  // the surface at a point of a square that is there
  const surfaceIn = (x, z) => sample('base', x, z) + sample('dh', x, z);

  // the changed flags of the box (and one texel round it)
  function refreshBox({ i0, i1, k0, k1 }) {
    i0--; i1++; k0--; k1++;
    const list = sitesNear(X0 + i0 * CELL, Z0 + k0 * CELL, X0 + (i1 + 1) * CELL, Z0 + (k1 + 1) * CELL);
    for (let k = k0; k <= k1; k++) {
      for (let i = i0; i <= i1; i++) {
        const s = squareAt(i, k), a = (k & 15) * TILE + (i & 15);
        news.add(s);
        const px = X0 + (i + 0.5) * CELL, pz = Z0 + (k + 0.5) * CELL;
        if (list.length) {
          const h = houseAt(list, px, pz, 0);
          if (h.s && h.depth > IN_WALL) { s.gone[a] = 0; continue; }
        }
        let g = 0;
        if (GROUNDS[s.kind[a]].hard) g = Math.min(1, Math.max(0, -s.dh[a] / (2 * BROKEN)));
        else if (blockDepth(px, pz) < -BLOCK_GAP) {
          for (let dk = -1; dk <= 1 && !g; dk++) for (let di = -1; di <= 1; di++) if (Math.abs(texel('dh', i + di, k + dk)) > CHANGED) { g = 1; break; }
        }
        s.gone[a] = g;
        if (!g) continue;
        for (const n of [s, squareAt(i - 1, k), squareAt(i, k - 1), squareAt(i - 1, k - 1)]) n.dug = true;      // a cell reaches to the next texel
        dugBox.i0 = Math.min(dugBox.i0, s.ti); dugBox.i1 = Math.max(dugBox.i1, s.ti);
        dugBox.k0 = Math.min(dugBox.k0, s.tk); dugBox.k1 = Math.max(dugBox.k1, s.tk);
      }
    }
  }

  // One cell of the map is soil for the collision when a corner changed and its centre is outside the houses. The
  // mesh has also the cells in the wall band (`band` m into a house): the shader cuts it at the outer wall faces
  // (a house that is turned against the map has no stepped edge).
  function cellShown(i, k, list, band = 0) {
    if (!(texel('gone', i, k) || texel('gone', i + 1, k) || texel('gone', i, k + 1) || texel('gone', i + 1, k + 1))) return false;
    if (!list.length) return true;
    const h = houseAt(list, X0 + (i + 1) * CELL, Z0 + (k + 1) * CELL, 0);
    return !h.s || h.depth <= band;
  }

  /** The texels of the page (pi, pk) with one texel round it: { map: RGBA half floats (surface - base, changed, thrown soil, base), kinds }. */
  function page(pi, pk) {
    const map = new Uint16Array(PAGE_W * PAGE_W * 4), kinds = new Uint8Array(PAGE_W * PAGE_W), i0 = pi * PAGE - 1, k0 = pk * PAGE - 1;
    for (let k = 0, q = 0; k < PAGE_W; k++) for (let i = 0; i < PAGE_W; i++, q++) {
      const s = squareAt(i0 + i, k0 + k), a = ((k0 + k) & 15) * TILE + ((i0 + i) & 15);
      map[4 * q + 3] = s ? half(s.base[a]) : NONE;
      if (!s) continue;
      map[4 * q] = half(s.dh[a]);
      map[4 * q + 1] = half(s.gone[a]);
      map[4 * q + 2] = half(s.dirt[a]);
      kinds[q] = s.kind[a];
    }
    return { map, kinds };
  }
  const heightAt = (i, k) => texel('base', i, k) + texel('dh', i, k);
  /** The drawn soil of the page (pi, pk): { pos, nor, idx } or null. */
  function mesh(pi, pk) {
    const idx = [], N = PAGE + 1, W = N + 2, i0 = pi * PAGE, k0 = pk * PAGE;
    for (let tk = 0; tk < 4; tk++) for (let ti = 0; ti < 4; ti++) {
      const s = store.get(keyOf(4 * pi + ti, 4 * pk + tk));
      if (!s?.dug) continue;
      const si = s.ti * TILE, sk = s.tk * TILE, list = sitesNear(X0 + si * CELL, Z0 + sk * CELL, X0 + (si + TILE + 1) * CELL, Z0 + (sk + TILE + 1) * CELL);
      for (let k = 0; k < TILE; k++) for (let i = 0; i < TILE; i++) {
        if (!cellShown(si + i, sk + k, list, IN_MESH)) continue;
        const a = (tk * TILE + k) * N + ti * TILE + i;
        idx.push(a, a + 1, a + N, a + 1, a + N + 1, a + N);
      }
    }
    if (!idx.length) return null;
    const H = new Float32Array(W * W), pos = new Float32Array(N * N * 3), nor = new Float32Array(N * N * 3);
    for (let k = 0; k < W; k++) for (let i = 0; i < W; i++) H[k * W + i] = heightAt(i0 + i - 1, k0 + k - 1);
    for (let k = 0, o = 0; k < N; k++) for (let i = 0; i < N; i++, o += 3) {
      const a = (k + 1) * W + i + 1, nx = H[a - 1] - H[a + 1], nz = H[a - W] - H[a + W], l = 1 / Math.hypot(nx, 2 * CELL, nz);
      pos.set([X0 + (i0 + i + 0.5) * CELL, H[a], Z0 + (k0 + k + 0.5) * CELL], o);
      nor.set([nx * l, 2 * CELL * l, nz * l], o);
    }
    return { pos, nor, idx: Uint32Array.from(idx) };
  }
  /** The faces of the soil in a square, for the physics. */
  function soil(s) {
    const out = [];
    if (s.dug) {
      const i0 = s.ti * TILE, k0 = s.tk * TILE, list = sitesNear(X0 + i0 * CELL, Z0 + k0 * CELL, X0 + (i0 + TILE + 1) * CELL, Z0 + (k0 + TILE + 1) * CELL);
      for (let k = k0; k < k0 + TILE; k++) for (let i = i0; i < i0 + TILE; i++) {
        if (!cellShown(i, k, list)) continue;
        const x = X0 + (i + 0.5) * CELL, z = Z0 + (k + 0.5) * CELL, a = heightAt(i, k), b = heightAt(i + 1, k), c = heightAt(i, k + 1), d = heightAt(i + 1, k + 1);
        out.push(x, a, z, x + CELL, b, z, x, c, z + CELL, x + CELL, b, z, x + CELL, d, z + CELL, x, c, z + CELL);
      }
    }
    return Float32Array.from(out);
  }
  /** The earth behind the basement walls of house `id` as faces: `drawn` = up to the highest rim (the shader cuts it), else up to the ground outside the wall. */
  function plates(id, drawn) {
    const s = sites.find((x) => x.id === id), out = [];
    if (!s) return new Float32Array(0);
    for (const e of s.edges) {
      const len = Math.hypot(e.bx - e.ax, e.bz - e.az), ux = (e.bx - e.ax) / len, uz = (e.bz - e.az) / len, lift = drawn ? 0.01 : 0;
      const at = (t, y) => { const x = e.ax + ux * t - e.nx * lift, z = e.az + uz * t - e.nz * lift; return [gameX(s, x, z), y, gameZ(s, x, z)]; };
      const top = (t) => { const x = e.ax + ux * t - e.nx * 0.15, z = e.az + uz * t - e.nz * 0.15; return surfaceY(gameX(s, x, z), gameZ(s, x, z)); };
      for (let t = 0, step = drawn ? len : 0.5; t < len; t += step) {
        const u = Math.min(len, t + step), h = drawn ? s.ground + RIM_MAX : Math.min(top(t), top(u));
        if (h > s.footing) out.push(...at(t, s.footing), ...at(u, h), ...at(u, s.footing), ...at(t, s.footing), ...at(t, h), ...at(u, h));
      }
    }
    return Float32Array.from(out);
  }
  /** Makes the squares along the walls of house `id`: the plates read the ground just outside the walls from the map. */
  function rim(id) {
    const s = sites.find((x) => x.id === id);
    for (const { ax, az, bx, bz, nx, nz } of s?.edges ?? []) {
      const n = Math.ceil(Math.hypot(bx - ax, bz - az) / 2);
      for (let q = 0; q <= n; q++) for (const o of [0.6, -0.4]) {
        const x = ax + ((bx - ax) * q) / n - nx * o, z = az + ((bz - az) * q) / n - nz * o;
        makeSquare(Math.floor((gameX(s, x, z) - X0) / SIDE), Math.floor((gameZ(s, x, z) - Z0) / SIDE));
      }
    }
  }
  function reset(s) {
    news.add(s);
    for (const m of [s.dh, s.dirt, s.gone]) m.fill(0);
    s.dug = false;
  }
  return {
    sites, baseY, groundAt, surfaceY, dugAt, goneIn, near, kindAt, knownRound, addBlocks, addGrid, removeGrid, page, mesh, soil, plates, rim, craters, half,
    setTriangles(fn) { triangles = fn; },
    /** Applies one blast: { A (radius of the bowl), D (its depth), kind, box: [x0, z0, x1, z1] } or null when the ground stays. */
    crater(x, y, z, r) {
      const p = plan(x, y, z, r);
      if (!p) return null;
      const b = carve(x, z, p);
      refreshBox(b);
      const c = { ...b, at: [x, y, z], r, box: boxOf(b) };
      craters.push(c);
      return c;
    },
    /** The hole of burrow `id`: its box. */
    burrow(id, x, y, z, r) {
      const b = sink(x, z, r);
      refreshBox(b);
      burrows.set(id, { ...b, at: [x, y, z], r, box: boxOf(b) });
      return burrows.get(id).box;
    },
    /** Burrow `id` is closed: the ground is as before it, with the craters. Its box, or null. */
    heal(id) {
      const h = burrows.get(id);
      if (!h) return null;
      burrows.delete(id);
      const only = new Set();
      for (let tk = (h.k0 - 1) >> 4; tk <= (h.k1 + 1) >> 4; tk++) for (let ti = (h.i0 - 1) >> 4; ti <= (h.i1 + 1) >> 4; ti++) only.add(store.get(keyOf(ti, tk)));
      for (const s of only) reset(s);
      const beside = (o) => o.i0 - 2 <= h.i1 + 18 && o.i1 + 2 >= h.i0 - 18 && o.k0 - 2 <= h.k1 + 18 && o.k1 + 2 >= h.k0 - 18;
      for (const c of craters) if (beside(c)) refreshBox(carve(c.at[0], c.at[2], c, only));
      for (const o of burrows.values()) if (beside(o)) refreshBox(sink(o.at[0], o.at[2], o.r, only));
      return h.box;
    },
    burrows,
    /** The craters are gone; the open burrows stay. */
    clear() {
      craters.length = 0;
      Object.assign(dugBox, { i0: Infinity, i1: -Infinity, k0: Infinity, k1: -Infinity });
      for (const s of store.values()) {
        if (!s.dug && !s.dirt.some(Boolean) && !s.dh.some(Boolean)) continue;
        reset(s);
      }
      for (const b of burrows.values()) refreshBox(sink(b.at[0], b.at[2], b.r));
    },
    /** The squares that changed since the last call. */
    take() {
      const out = [...news];
      news.clear();
      return out;
    },
  };
}
