#!/usr/bin/env bun
// The ground of the game round the places of the sectors, for tools/sectors.py: what a player meets there, on a grid.
//   bun tools/sector_ground.mjs <jobs.json>      { cell, out, windows: [{ id, x0, z0, n }] } -> <out>/<id>.bin
// It asks the code of the page for the tiles and the site, so the heights and the walls are those of the game. The tiles come from
// where tools/tiles.mjs takes them: TILES=<directory>, else build/town and the host.
// A file has n × n cells, z first: the height of the ground (f32, NaN = none), its kind (u8, ground.js, 255 = none), what is there (u8, bits of WHAT).
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { CURB, SITE_RECT } from '../web/src/destruction/ground.js';
import { buildPlants } from '../web/src/plants.js';
import { buildSite } from '../web/src/site.js';
import { buildSiteRoads } from '../web/src/territory/tile.js';
import { store } from './tiles.mjs';

/**
 * `wall`: a house, a wall, a fence, any other solid. `pole`: a tree, a pole, a sign. `house`: a wall of a house of the site (those of the tiles are
 * in town_meta.json). `high`: a solid that the dead cannot leap over. `gate`: a gate or a wicket, a `wall` too.
 */
export const WHAT = { wall: 1, pole: 2, water: 4, curb: 8, house: 16, high: 32, gate: 64 };
const OVER = 0.1;       // m over the ground: what is lower is no obstacle
const LEAP = 2.35;      // m: HOP_H of game/zombies/brain.gd
const THING = 4;        // KIND of web/src/territory/things.js: what is no part of a fence
const MODELS = join(dirname(dirname(fileURLToPath(import.meta.url))), 'models');

const buffer = async (name) => { const b = readFileSync(join(MODELS, name)); return b.buffer.slice(b.byteOffset, b.byteOffset + b.length); };
const json = async (name) => JSON.parse(readFileSync(join(MODELS, name), 'utf8'));

/** An answer of the worker (web/src/pack.js): its JSON and its runs of numbers. */
function unpack(buf) {
  const n = new DataView(buf).getUint32(0, true), base = (4 + n + 3) & ~3;
  return { doc: JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 4, n))), run: ([at, bytes], T = Float32Array) => new T(buf, base + at, bytes / T.BYTES_PER_ELEMENT) };
}

/** What stands in a tile or in the site: { ground: [[faces, kind]], solid: [[faces, bits]], water: [faces], points: [[x, z]], walls: [[ax, az, bx, bz]] } */
function thingsOf({ doc, run }, out) {
  const T = doc.things, rows = run(T.things), solids = run(T.solids);
  for (let i = 0; i < rows.length; i += 14) {
    const [, kind, x, , z, yaw, , reach, , , first, boxes] = rows.subarray(i, i + 14);
    if (!boxes) { const r = reach / 1.6, c = r * Math.cos(yaw), s = r * Math.sin(yaw); out.walls.push([x - c, z + s, x + c, z - s]); continue; }      // a gate
    for (let b = first; b < first + boxes; b++) {
      const [cx, cy, cz, hx, hy, hz, qx, qy, qz, qw] = solids.subarray(10 * b, 10 * b + 10);
      const X = [1 - 2 * (qy * qy + qz * qz), 2 * (qx * qy + qz * qw), 2 * (qx * qz - qy * qw)], Z = [2 * (qx * qz + qy * qw), 2 * (qy * qz - qx * qw), 1 - 2 * (qx * qx + qy * qy)];
      const p = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([u, w]) => [cx + u * hx * X[0] + w * hz * Z[0], cy + hy, cz + u * hx * X[2] + w * hz * Z[2]]);
      out.solid.push([[...p[0], ...p[1], ...p[2], ...p[0], ...p[2], ...p[3]], kind === THING ? WHAT.pole : WHAT.wall]);
    }
  }
}

function partsOf(pack) {
  const { doc, run } = pack, out = { ground: [], solid: [], water: [], points: [], walls: [] };
  for (const s of doc.solids) {
    const faces = run(s.faces);
    if (s.shore) out.water.push(faces);
    else if (s.ground >= 0) out.ground.push([faces, s.ground]);
    else out.solid.push([faces, WHAT.wall]);
  }
  for (const g of doc.grass ?? []) if (g.material === '') out.water.push(run(g.faces));
  if (doc.trees) { const t = run(doc.trees); for (let i = 0; i < t.length; i += 10) out.points.push([t[i + 1], t[i + 3]]); }
  if (doc.things) thingsOf(pack, out);
  return out;
}

async function siteParts() {
  const meta = await json('k16_meta.json'), quarter = await json('kvartal.json'), roads = await buffer('site_roads.glb');
  const site = unpack(await buildSite(await buffer('k16.glb'), await buffer('kvartal.glb'), meta, quarter, roads)), out = { ground: [], solid: [], water: [], points: [], walls: [] };
  for (const b of site.doc.collision) {
    const faces = site.run(b.faces);
    if (b.house < 0 && b.ground !== null) out.ground.push([faces, b.ground]);
    else out.solid.push([faces, WHAT.wall | (b.house >= 0 && !b.yard ? WHAT.house : 0)]);
  }
  const S = SITE_RECT, along = unpack(await buildSiteRoads({ url: 'site_roads.glb', ground: meta.ground, tile: { x0: S[0], z0: S[1], size: Math.max(S[2] - S[0], S[3] - S[1]) } }, buffer));
  thingsOf(along, out);
  for (const s of along.doc.solids) out.solid.push([along.run(s.faces), WHAT.wall]);
  for (const [, x, , z] of unpack(await buildPlants(buffer)).doc.list) out.points.push([x, z]);
  const P = meta.pond.poly;
  out.water.push(P.slice(2).flatMap((c, i) => [P[0], P[i + 1], c].flatMap(([x, z]) => [x, 0, z])));      // a fan
  return out;
}

class Window {
  constructor({ id, x0, z0, n }, cell) {
    Object.assign(this, { id, x0, z0, n, cell, h: new Float32Array(n * n).fill(NaN), kind: new Uint8Array(n * n).fill(255), what: new Uint8Array(n * n) });
  }
  meets([x0, z0, x1, z1]) { const e = this.n * this.cell; return x0 < this.x0 + e && x1 > this.x0 && z0 < this.z0 + e && z1 > this.z0; }
  at(x, z) { const i = Math.floor((x - this.x0) / this.cell), k = Math.floor((z - this.z0) / this.cell); return i < 0 || k < 0 || i >= this.n || k >= this.n ? -1 : k * this.n + i; }
  /** Calls `fn(cell, y)` for the middle of each cell under the triangles. */
  under(f, fn) {
    const { n, cell } = this;
    for (let t = 0; t < f.length; t += 9) {
      const ax = (f[t] - this.x0) / cell - 0.5, az = (f[t + 2] - this.z0) / cell - 0.5, bx = (f[t + 3] - this.x0) / cell - 0.5, bz = (f[t + 5] - this.z0) / cell - 0.5, cx = (f[t + 6] - this.x0) / cell - 0.5, cz = (f[t + 8] - this.z0) / cell - 0.5;
      const i0 = Math.max(0, Math.ceil(Math.min(ax, bx, cx))), i1 = Math.min(n - 1, Math.floor(Math.max(ax, bx, cx))), k0 = Math.max(0, Math.ceil(Math.min(az, bz, cz))), k1 = Math.min(n - 1, Math.floor(Math.max(az, bz, cz)));
      const d = (bz - cz) * (ax - cx) + (cx - bx) * (az - cz);
      if (Math.abs(d) < 1e-9) continue;
      for (let k = k0; k <= k1; k++) for (let i = i0; i <= i1; i++) {
        const u = ((bz - cz) * (i - cx) + (cx - bx) * (k - cz)) / d, v = ((cz - az) * (i - cx) + (ax - cx) * (k - cz)) / d;
        if (u >= -1e-6 && v >= -1e-6 && u + v <= 1 + 1e-6) fn(k * n + i, u * f[t + 1] + v * f[t + 4] + (1 - u - v) * f[t + 7]);
      }
    }
  }
  /** Marks all cells that the triangles touch over the ground, also those of an upright wall. */
  touch(f, bits) {
    const e = this.n * this.cell;
    for (let t = 0; t < f.length; t += 9) {
      const xs = [f[t], f[t + 3], f[t + 6]], ys = [f[t + 1], f[t + 4], f[t + 7]], zs = [f[t + 2], f[t + 5], f[t + 8]];
      if (Math.min(...xs) > this.x0 + e || Math.max(...xs) < this.x0 || Math.min(...zs) > this.z0 + e || Math.max(...zs) < this.z0) continue;
      const long = Math.max(...[0, 1, 2].map((k) => Math.hypot(xs[k] - xs[(k + 1) % 3], ys[k] - ys[(k + 1) % 3], zs[k] - zs[(k + 1) % 3]))), m = Math.max(1, Math.ceil(long / (0.5 * this.cell)));
      for (let a = 0; a <= m; a++) for (let b = 0; a + b <= m; b++) {
        const u = a / m, v = b / m, w = 1 - u - v, c = this.at(u * xs[0] + v * xs[1] + w * xs[2], u * zs[0] + v * zs[1] + w * zs[2]);
        if (c < 0) continue;
        const over = u * ys[0] + v * ys[1] + w * ys[2] - this.h[c];
        if (!(over <= OVER)) this.what[c] |= over <= LEAP ? bits : bits | WHAT.high;
      }
    }
  }
  ground(p) {
    for (const [f, kind] of p.ground) this.under(f, (c, y) => {
      if (kind === CURB) this.what[c] |= WHAT.curb;
      if (this.h[c] >= y) return;
      this.h[c] = y;
      this.kind[c] = kind;
    });
  }
  stands(p) {
    for (const [f, bits] of p.solid) this.touch(f, bits);
    for (const f of p.water) { this.under(f, (c) => { this.what[c] |= WHAT.water; }); }
    for (const [x, z] of p.points) { const c = this.at(x, z); if (c >= 0) this.what[c] |= WHAT.pole; }
    for (const [ax, az, bx, bz] of p.walls) for (let k = 0; k <= 20; k++) { const c = this.at(ax + (bx - ax) * k / 20, az + (bz - az) * k / 20); if (c >= 0) this.what[c] |= WHAT.wall | WHAT.gate; }
  }
  bytes() { return Buffer.concat([this.h, this.kind, this.what].map((a) => Buffer.from(a.buffer))); }
}

if (import.meta.main) {
  const jobs = JSON.parse(readFileSync(process.argv[2], 'utf8')), { built, x0, z0, size } = (await json('town_meta.json')).tiles;
  mkdirSync(jobs.out, { recursive: true });
  let site = null, n = 0;
  // one place after the other: the tiles of all places together need more than 10 GB
  for (const job of jobs.windows) {
    const w = new Window(job, jobs.cell), parts = w.meets(SITE_RECT) ? [site ??= await siteParts()] : [];
    for (const [i, j] of built) {
      if (!w.meets([x0 + size * i, z0 + size * j, x0 + size * (i + 1), z0 + size * (j + 1)])) continue;
      const pack = unpack(await store.build(`tile/${i}_${j}`));
      if (pack.doc.missing) throw new Error(`tile ${i},${j}: ${pack.doc.missing}`);
      parts.push(partsOf(pack));
      n++;
    }
    for (const p of parts) w.ground(p);      // all of it before the first wall: a wall stands over the ground of the next tile too
    for (const p of parts) w.stands(p);
    writeFileSync(join(jobs.out, `${w.id}.bin`), w.bytes());
    Bun.gc(true);
  }
  console.log(`${jobs.windows.length} places, ${n} tiles`);
}
