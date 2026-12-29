#!/usr/bin/env bun
// Two faces in one plane flicker (requirement 71). This looks for them in the meshes that the page gets from its worker
// (web/src/territory/), from the points where a player stands: no browser, no graphics card.
//   doubled.mjs <plan.json> <out.json>        TILES=<directory> as in tools/tiles.mjs
// plan: { houses: [id], inside: [id], views: [{ name, x, z, yaw, pitch, fov }] }   houses: from the two long sides; inside: from each room too
// out:  { views, failed: [text], doubled: [{ view, house, at, bad, worst: [[place, pixels, names]] }], base: the same of simple houses, blind }
//
// For each pixel: the distance of the first surface, then the surfaces within GAP of it. Two or more in an area, not only on a
// line where two walls meet, are two faces in one plane. `blind` = views where a copy put on the wall was not found: must be 0.
import { readFileSync, writeFileSync } from 'node:fs';
import { OPAQUE } from '../web/src/territory/materials.js';
import { KEEP_BIT } from '../web/src/territory/tile.js';

const W = 1280, H = 720, GAP = 0.0015, FAR = 120, ROOMS_AT = 45, EYE = 1.63;      // what is farther has its own views
// the glass, the marks and the waters are drawn in another way; the board behind a window goes when the rooms are there
const LAYERS = new Set(['ground', 'town', 'inside', 'shrub', 'film']);
const BLIND = OPAQUE.indexOf('k16_dt_blind');

/** A pack of the worker: its document and its runs. */
export function openPack(buf) {
  const n = new DataView(buf).getUint32(0, true), base = (4 + n + 3) & ~3;
  const run = (T) => ([at, bytes]) => new T(buf, base + at, bytes / T.BYTES_PER_ELEMENT);
  return { doc: JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 4, n))), floats: run(Float32Array), shorts: run(Uint16Array), ints: run(Uint32Array) };
}

/** The drawn pieces of a pack: { pos, idx, box, name(vertex) }. `houseOf` = the house of the number of a room. */
function pieces(pack, list, houseOf, part = '') {
  return list.filter((s) => LAYERS.has(s.layer)).map((s) => {
    const all = pack.floats(s.a), stride = all.length / s.n, at = stride - 2;      // the last two numbers of a vertex: custom0
    const idx = s.n <= 65536 ? pack.shorts(s.i) : pack.ints(s.i);
    return {
      pos: pack.floats(s.v).subarray(0, 3 * s.n), idx, box: s.box, skip: s.layer === 'inside' ? (v) => all[v * stride + at] === BLIND : null,
      name(v) {
        const material = s.layer === 'shrub' || s.layer === 'film' ? `k16_dt_st_${s.layer}` : OPAQUE[all[v * stride + at]], room = all[v * stride + at + 1];
        return part ? `${part}:${material}` : `${material}#${room === KEEP_BIT ? '' : houseOf(room & (KEEP_BIT - 1)) ?? ''}`;
      },
    };
  });
}

/** The same piece at the place of a row of a MultiMesh (12 or 16 numbers). */
function placed(p, m, o) {
  const pos = new Float32Array(p.pos.length), box = [Infinity, Infinity, Infinity, -Infinity, -Infinity, -Infinity];
  for (let k = 0; k < pos.length; k += 3) for (let a = 0; a < 3; a++) {
    const v = m[o + 4 * a] * p.pos[k] + m[o + 4 * a + 1] * p.pos[k + 1] + m[o + 4 * a + 2] * p.pos[k + 2] + m[o + 4 * a + 3];
    pos[k + a] = v;
    if (v < box[a]) box[a] = v;
    if (v > box[a + 3]) box[a + 3] = v;
  }
  return { ...p, pos, box };
}

export const camera = ({ x, y, z, yaw, pitch = 0, fov = 70 }) => {
  const cy = Math.cos(yaw), sy = Math.sin(yaw), cp = Math.cos(pitch), sp = Math.sin(pitch), tan = Math.tan(fov * Math.PI / 360);
  return { at: [x, y, z], f: [-sy * cp, sp, -cy * cp], r: [cy, 0, -sy], u: [sy * sp, cp, cy * sp], tan };
};

/** Is a box of a piece near and before the camera. */
function inView({ at, f }, box) {
  let d = 0, front = 0;
  for (let k = 0; k < 3; k++) {
    d += Math.max(box[k] - at[k], 0, at[k] - box[k + 3]) ** 2;
    front += f[k] * ((f[k] > 0 ? box[k + 3] : box[k]) - at[k]);
  }
  return front > 0 && d < FAR * FAR;
}

/**
 * Calls `hit(pixel, distance, piece, triangle)` for each surface at each pixel. A ray d meets a triangle when d·(a×b), d·(b×c), d·(c×a)
 * have one sign, and 1/distance is linear in the picture: so nothing must be clipped at the camera.
 */
function trace(cam, list, long, hit) {
  const { at, f, r, u, tan } = cam, ax = tan * W / H, linear = new Float64Array(12);
  // n·d for the pixel (px, py) = o[0] + o[1] px + o[2] py
  const put = (o, x, y, z) => {
    const nf = x * f[0] + y * f[1] + z * f[2], nr = (x * r[0] + y * r[1] + z * r[2]) * ax, nu = (x * u[0] + y * u[1] + z * u[2]) * tan;
    linear[o] = nf + nr * (1 / W - 1) + nu * (1 - 1 / H);
    linear[o + 1] = 2 * nr / W;
    linear[o + 2] = -2 * nu / H;
  };
  for (const p of list) {
    const { pos, idx, skip } = p;
    for (let t = 0; t < idx.length; t += 3) {
      if (skip?.(idx[t])) continue;
      const i = 3 * idx[t], j = 3 * idx[t + 1], k = 3 * idx[t + 2];
      const x0 = pos[i] - at[0], y0 = pos[i + 1] - at[1], z0 = pos[i + 2] - at[2], x1 = pos[j] - at[0], y1 = pos[j + 1] - at[1], z1 = pos[j + 2] - at[2], x2 = pos[k] - at[0], y2 = pos[k + 1] - at[1], z2 = pos[k + 2] - at[2];
      const d0 = x0 * f[0] + y0 * f[1] + z0 * f[2], d1 = x1 * f[0] + y1 * f[1] + z1 * f[2], d2 = x2 * f[0] + y2 * f[1] + z2 * f[2];
      if (d0 <= 0 && d1 <= 0 && d2 <= 0) continue;
      let left = 0, right = W - 1, top = 0, bottom = H - 1;
      if (d0 > 0.01 && d1 > 0.01 && d2 > 0.01) {
        const sx = (x, y, z, d) => ((x * r[0] + y * r[1] + z * r[2]) / d / ax + 1) * W / 2 - 0.5, sy = (x, y, z, d) => (1 - (x * u[0] + y * u[1] + z * u[2]) / d / tan) * H / 2 - 0.5;
        const a = sx(x0, y0, z0, d0), b = sx(x1, y1, z1, d1), c = sx(x2, y2, z2, d2), q = sy(x0, y0, z0, d0), v = sy(x1, y1, z1, d1), w = sy(x2, y2, z2, d2);
        left = Math.max(0, Math.ceil(Math.min(a, b, c))); right = Math.min(W - 1, Math.floor(Math.max(a, b, c)));
        top = Math.max(0, Math.ceil(Math.min(q, v, w))); bottom = Math.min(H - 1, Math.floor(Math.max(q, v, w)));
        if (left > right || top > bottom) continue;
      }
      const ex = x1 - x0, ey = y1 - y0, ez = z1 - z0, gx = x2 - x0, gy = y2 - y0, gz = z2 - z0;
      const nx = ey * gz - ez * gy, ny = ez * gx - ex * gz, nz = ex * gy - ey * gx, c = nx * x0 + ny * y0 + nz * z0;
      if (Math.abs(c) < 1e-12) continue;
      put(0, y0 * z1 - z0 * y1, z0 * x1 - x0 * z1, x0 * y1 - y0 * x1);
      put(3, y1 * z2 - z1 * y2, z1 * x2 - x1 * z2, x1 * y2 - y1 * x2);
      put(6, y2 * z0 - z2 * y0, z2 * x0 - x2 * z0, x2 * y0 - y2 * x0);
      put(9, nx / c, ny / c, nz / c);
      const s = c > 0 ? 1 : -1;
      for (let py = top; py <= bottom; py++) {
        const a = s * (linear[0] + linear[2] * py), b = s * (linear[3] + linear[5] * py), q = s * (linear[6] + linear[8] * py), w = linear[9] + linear[11] * py;
        const da = s * linear[1], db = s * linear[4], dq = s * linear[7];
        // the pixels of the row where all three are not below 0
        let lo = left, hi = right;
        if (da > 0) lo = Math.max(lo, Math.ceil(-a / da)); else if (da < 0) hi = Math.min(hi, Math.floor(-a / da)); else if (a < 0) continue;
        if (db > 0) lo = Math.max(lo, Math.ceil(-b / db)); else if (db < 0) hi = Math.min(hi, Math.floor(-b / db)); else if (b < 0) continue;
        if (dq > 0) lo = Math.max(lo, Math.ceil(-q / dq)); else if (dq < 0) hi = Math.min(hi, Math.floor(-q / dq)); else if (q < 0) continue;
        for (let px = lo; px <= hi; px++) {
          const back = w + linear[10] * px;
          if (back > 0) hit(py * W + px, long[py * W + px] / back, p, t);
        }
      }
    }
  }
}

const LONG = new Map();
/** The length of the ray of each pixel. */
function rays(tan) {
  if (!LONG.has(tan)) {
    const out = new Float64Array(W * H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) out[y * W + x] = Math.hypot(1, ((2 * x + 1) / W - 1) * tan * W / H, (1 - (2 * y + 1) / H) * tan);
    LONG.set(tan, out);
  }
  return LONG.get(tan);
}

/** The faces in one plane in a view: { bad, worst: [[place, pixels, names]], first } (`first` = the distances). */
export function doubled(cam, all) {
  const list = all.filter((p) => inView(cam, p.box)), long = rays(cam.tan), first = new Float64Array(W * H).fill(Infinity), count = new Uint8Array(W * H);
  trace(cam, list, long, (i, d) => { if (d < first[i]) first[i] = d; });
  trace(cam, list, long, (i, d) => { if (d - first[i] <= GAP && count[i] < 255) count[i]++; });
  const cells = new Map();
  let bad = 0;
  for (let y = 2; y < H - 2; y++) for (let x = 2; x < W - 2; x++) {
    let area = true;
    for (let b = -2; area && b <= 2; b++) for (let a = -2; area && a <= 2; a++) area = count[(y + b) * W + x + a] > 1;
    if (!area) continue;
    bad++;
    const key = (y >> 5) * 64 + (x >> 5), c = cells.get(key);
    if (c) c[0]++; else cells.set(key, [1, y * W + x]);
  }
  const worst = [...cells.values()].sort((a, b) => b[0] - a[0]).slice(0, 4), names = new Map(worst.map(([, i]) => [i, new Set()]));
  if (bad) trace(cam, list, long, (i, d, p, t) => { if (d - first[i] <= GAP) names.get(i)?.add(p.name(p.idx[t])); });
  return { bad, first, worst: worst.map(([n, i]) => [place(cam, first, i).map((v) => +v.toFixed(3)), n, [...names.get(i)]]) };
}

/** The place in the game of a pixel. */
function place({ at, f, r, u, tan }, first, i) {
  const x = ((2 * (i % W) + 1) / W - 1) * tan * W / H, y = (1 - (2 * Math.floor(i / W) + 1) / H) * tan, t = first[i] / Math.hypot(1, x, y);
  return at.map((v, k) => v + t * (f[k] + x * r[k] + y * u[k]));
}

/** A square of 0.4 m on the wall in the middle of the picture, in its own plane: null when no near wall is there. */
function copyOf(cam, all, first) {
  const i = (H / 2) * W + W / 2;
  if (!(first[i] < 15)) return null;
  let wall = null;
  trace(cam, all.filter((p) => inView(cam, p.box)), rays(cam.tan), (q, d, p, t) => { if (q === i && d === first[i]) wall = [p, t]; });
  if (!wall || !/^k16_dt_(ex|in)_/.test(wall[0].name(wall[0].idx[wall[1]]))) return null;
  const [p, t] = wall, corner = (k) => { const o = 3 * p.idx[t + k]; return [p.pos[o], p.pos[o + 1], p.pos[o + 2]]; }, [a, b, c] = [0, 1, 2].map(corner);
  const sub = (u, v) => u.map((x, k) => x - v[k]), cross = (u, v) => [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]], unit = (v) => { const l = Math.hypot(...v); return v.map((x) => x / l); };
  const n = unit(cross(sub(b, a), sub(c, a))), along = unit(sub(b, a)), up = cross(n, along), at = place(cam, first, i);
  if (Math.abs(n[0] * cam.f[0] + n[1] * cam.f[1] + n[2] * cam.f[2]) < 0.2) return null;      // seen along its plane the square is a line
  // a frame or a rail is narrower than the square: it must lie on the wall with its corners too
  const seen = ([u, v]) => {
    const d = at.map((x, k) => x + 0.18 * (u * along[k] + v * up[k]) - cam.at[k]), dot = (q) => d[0] * q[0] + d[1] * q[1] + d[2] * q[2], z = dot(cam.f);
    const x = Math.floor((dot(cam.r) / z / (cam.tan * W / H) + 1) * W / 2), y = Math.floor((1 - dot(cam.u) / z / cam.tan) * H / 2);
    if (z <= 0 || x < 0 || x >= W || y < 0 || y >= H) return false;
    const there = place(cam, first, y * W + x);
    return Math.abs(n[0] * (there[0] - at[0]) + n[1] * (there[1] - at[1]) + n[2] * (there[2] - at[2])) < 0.002;
  };
  if (![[-1, -1], [1, -1], [1, 1], [-1, 1], [0, -1], [1, 0], [0, 1], [-1, 0]].every(seen)) return null;
  const pos = Float32Array.from([[-1, -1], [1, -1], [1, 1], [-1, 1]].flatMap(([u, v]) => at.map((x, k) => x + 0.2 * (u * along[k] + v * up[k]))));
  return { pos, idx: [0, 1, 2, 0, 2, 3], box: [...at.map((v) => v - 0.3), ...at.map((v) => v + 0.3)], skip: null, name: () => 'copy' };
}

/** The places of a house: the two long sides from the street, the middle of each room. */
function placesOf(h, inside, ground) {
  const [cx, cz, turn, , wide] = h.rect, s = Math.sin(turn), c = Math.cos(turn), out = [];
  for (const way of [-1, 1]) {
    const d = wide / 2 + 9, x = cx + way * s * d, z = cz + way * c * d;
    out.push({ name: way < 0 ? 'side_a' : 'side_b', x, z, y: ground(x, z) + EYE, yaw: Math.atan2(x - cx, z - cz) });
  }
  if (inside) for (const [i, r] of h.rooms.entries()) {
    const x = (r.rect[0] + r.rect[2]) / 2, z = (r.rect[1] + r.rect[3]) / 2, along = r.rect[2] - r.rect[0] > r.rect[3] - r.rect[1];
    out.push({ name: `room${i}_${r.title}`, x: cx + x * c + z * s, z: cz - x * s + z * c, y: r.y + EYE, yaw: turn + (along ? Math.PI / 2 : 0) });
  }
  return out;
}

/** The houses of a tile from the runs of web/src/territory/houses.js. */
function housesOf({ doc, floats }) {
  const { words } = doc.houses, list = floats(doc.houses.list), rooms = floats(doc.houses.rooms), chunks = floats(doc.houses.chunks), out = [];
  for (let o = 0; o < list.length; o += 24) {
    const own = Array.from({ length: list[o + 17] }, (_, k) => (list[o + 16] + k) * 21).filter((r) => rooms[r + 15] > 0.5);
    out.push({
      id: list[o], first: list[o + 1], count: list[o + 17], rect: [...list.subarray(o + 11, o + 16)],
      rooms: own.map((r) => ({ title: words[rooms[r]], y: rooms[r + 9], rect: [...rooms.subarray(r + 11, r + 15)] })),
      chunks: Array.from({ length: list[o + 23] }, (_, k) => chunks[(list[o + 22] + k) * 7]),
    });
  }
  return out;
}

export async function run(plan, store, meta) {
  const T = meta.tiles, tiles = new Map(), built = new Set(T.built.map((t) => t.join())), failed = [], parts = openPack(await store.build('parts')), ofRoom = [];
  const houseOf = (n) => ofRoom[n], limits = { doubled: [], base: [] };
  const tileAt = (x, z) => [Math.floor((x - T.x0) / T.size), Math.floor((z - T.z0) / T.size)];
  async function load(i, j) {
    const key = `${i},${j}`;
    if (!built.has(key)) return null;
    if (tiles.has(key)) return tiles.get(key);
    const pack = openPack(await store.build(`tile/${i}_${j}`)), { doc } = pack, houses = housesOf(pack);
    if (doc.missing) failed.push(`${key}: ${doc.missing}`);
    for (const h of houses) for (let k = 0; k < h.count; k++) ofRoom[h.first + k] = h.id;
    const all = pieces(pack, doc.surfaces, houseOf);
    for (const e of doc.entries) {
      const rows = pack.floats(e.rows), wide = rows.length / e.n, shape = pieces(parts, parts.doc.parts[e.part] ?? [], houseOf, e.part);
      for (let n = 0; n < e.n; n++) for (const p of shape) all.push(placed(p, rows, n * wide));
    }
    tiles.set(key, { all, houses, hf: pack.floats(doc.hf), x0: T.x0 + i * T.size, z0: T.z0 + j * T.size, rooms: new Map() });
    if (tiles.size > 12) tiles.delete(tiles.keys().next().value);      // the memory of the machine
    return tiles.get(key);
  }
  async function near(x, z, far) {
    const [i0, j0] = tileAt(x - far, z - far), [i1, j1] = tileAt(x + far, z + far), out = [];
    for (let i = i0; i <= i1; i++) for (let j = j0; j <= j1; j++) { const t = await load(i, j); if (t) out.push(t); }
    return out;
  }
  const heightIn = (t) => (x, z) => {
    const n = Math.sqrt(t.hf.length), c = T.size / (n - 1), a = Math.min(n - 2, Math.max(0, Math.floor((x - t.x0) / c))), b = Math.min(n - 2, Math.max(0, Math.floor((z - t.z0) / c)));
    return Math.max(...[t.hf[b * n + a], t.hf[b * n + a + 1], t.hf[(b + 1) * n + a], t.hf[(b + 1) * n + a + 1]].filter((v) => !Number.isNaN(v)));
  };
  const views = [];
  for (const id of plan.houses ?? []) {
    const m = meta.houses.find((h) => h.i === id), t = m && await load(...tileAt(...m.c)), h = t?.houses.find((q) => q.id === id);
    if (!h) { failed.push(`house ${id} is not in its tile`); continue; }
    views.push(...placesOf(h, (plan.inside ?? []).includes(id), heightIn(t)).map((p) => ({ ...p, house: id })));
  }
  for (const v of plan.views ?? []) views.push({ ...v, y: heightIn(await load(...tileAt(v.x, v.z)))(v.x, v.z) + EYE });
  let blind = 0, tested = 0;
  for (const v of views) {
    const cam = camera(v), all = [];
    for (const t of await near(v.x, v.z, FAR)) {
      all.push(...t.all);
      for (const h of t.houses) {
        if (Math.hypot(h.rect[0] - v.x, h.rect[1] - v.z) - Math.hypot(h.rect[3], h.rect[4]) / 2 > ROOMS_AT) continue;
        for (const c of h.chunks) {
          const name = `chunk/${h.id}_${c}`;
          if (!t.rooms.has(name)) t.rooms.set(name, store.build(name).then((b) => { const p = openPack(b); return pieces(p, p.doc.surfaces, houseOf); }).catch((e) => { failed.push(`${name}: ${e.message}`); return []; }));
          all.push(...await t.rooms.get(name));
        }
      }
    }
    const { bad, worst, first } = doubled(cam, all), copy = copyOf(cam, all, first);
    if (copy) { tested++; if (doubled(cam, [...all, copy]).bad <= bad) blind++; }
    // a pair of simple houses is a fault of the base tile: it goes when they get their detail
    if (bad) limits[worst.some(([, , n]) => n.some((s) => s.includes('k16_dt_'))) ? 'doubled' : 'base'].push({ view: v.name, house: v.house ?? null, at: [+v.x.toFixed(1), +v.z.toFixed(1)], bad, worst });
  }
  return { views: views.length, failed: [...new Set(failed)], ...limits, tested, blind };
}

if (import.meta.main) {
  const { store } = await import('./tiles.mjs'), [plan, out] = process.argv.slice(2);
  const meta = JSON.parse(readFileSync(new URL('../models/town_meta.json', import.meta.url), 'utf8'));
  const r = await run(JSON.parse(readFileSync(plan, 'utf8')), store, meta);
  writeFileSync(out, JSON.stringify(r));
  console.log(`${r.views} views, doubled faces in ${r.doubled.length}, in simple houses ${r.base.length}, ${r.failed.length} files failed, ${r.blind} of ${r.tested} controls not found`);
}
