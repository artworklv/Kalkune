#!/usr/bin/env bun
// The colour of the walls and the roof of each house for the far layer (web/src/territory/far.js): web/src/territory/farColors.json.
//   TILES=<directory with the streamed files> tools/far_colors.mjs
// Run it when the tiles change. Without these colours each far house was the same pale sand until its tile came.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { readTile } from '../web/src/territory/readTile.js';
import { createStore } from '../web/src/territory/store.js';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), json = (n) => JSON.parse(readFileSync(join(ROOT, 'models', n), 'utf8')), meta = json('town_meta.json'), detailed = json('detail.json').tiles;
// the mean (linear) of the texture of each material times its colour
const MEAN = {
  dt_ex_boards_green: [0.165, 0.233, 0.184], dt_ex_boards_h: [0.501, 0.501, 0.499], dt_ex_boards_peel: [0.326, 0.285, 0.230], dt_ex_boards_v: [0.502, 0.502, 0.500],
  dt_ex_brick_old: [0.654, 0.305, 0.184], dt_ex_brick_red: [0.669, 0.273, 0.178], dt_ex_brick_silicate: [0.799, 0.767, 0.672], dt_ex_concrete: [0.803, 0.803, 0.803],
  dt_ex_log: [0.566, 0.565, 0.566], dt_ex_metal: [0.687, 0.686, 0.686], dt_ex_panel: [0.811, 0.811, 0.811], dt_ex_plaster: [0.824, 0.824, 0.824],
  dt_ex_plaster_worn: [0.661, 0.661, 0.659], dt_ex_roof_felt: [0.257, 0.244, 0.198], dt_ex_roof_metal: [0.234, 0.232, 0.231], dt_ex_roof_slate: [0.686, 0.706, 0.694],
  dt_ex_roof_tile: [0.421, 0.281, 0.141], lake_paint: [0.517, 0.472, 0.469], lake_roof: [0.494, 0.488, 0.482], lake_solid: [1.000, 1.000, 1.000],
  sands_concrete: [0.559, 0.507, 0.396], town_roof_felt: [0.025, 0.024, 0.019], town_roof_metal: [0.192, 0.186, 0.181], town_roof_slate: [0.172, 0.178, 0.173],
  town_wall_brick: [0.358, 0.234, 0.167], town_wall_panel: [0.269, 0.237, 0.165], town_wall_plaster: [0.407, 0.366, 0.359], town_wall_silicate: [0.430, 0.186, 0.097],
  town_wall_wood: [0.195, 0.144, 0.084],
};
const wall = /^k16_(town_wall_|dt_ex_(boards|brick|concrete|log|metal|panel|plaster|plaster_worn)|lake_(solid|paint)|sands_concrete)/, roof = /^k16_(town_roof_|dt_ex_roof_|lake_roof)/;
const TILES = process.env.TILES, HOST = 'https://tiles', get = async (url) => { const b = readFileSync(url.startsWith(HOST) ? TILES + url.slice(HOST.length) : url); return b.buffer.slice(b.byteOffset, b.byteOffset + b.length); };
const store = createStore({ models: join(ROOT, 'models'), host: HOST, get });
const sums = new Map();      // house -> [wall r, g, b, area, roof r, g, b, area]
for (const [i, j] of meta.tiles.built) {
  const [base, ...more] = await store.files(i, j), detail = more.find((f) => /\/d_/.test(f)), files = [await get(base)], drop = new Set(detailed[`${i},${j}`]?.drop);
  if (detail) files.push(await get(detail));
  for (const [n, buf] of files.entries()) for (const m of (await readTile(buf)).meshes) {
    const at = wall.test(m.material) ? 0 : roof.test(m.material) ? 4 : -1, mean = MEAN[m.material.slice(4)];
    if (at < 0 || !m.fid || !mean) continue;
    const { pos, idx, col, fid } = m, w = col ? col.length / (pos.length / 3) : 0;
    for (let t = 0; t < idx.length; t += 3) {
      const [a, b, c] = [0, 1, 2].map((k) => idx[t + k]), id = fid[a];
      if (n === 0 && drop.has(id)) continue;
      const u = [0, 1, 2].map((k) => pos[3 * b + k] - pos[3 * a + k]), v = [0, 1, 2].map((k) => pos[3 * c + k] - pos[3 * a + k]);
      const area = Math.hypot(u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]);
      let s = sums.get(id);
      if (!s) sums.set(id, s = [0, 0, 0, 0, 0, 0, 0, 0]);
      for (let k = 0; k < 3; k++) s[at + k] += area * mean[k] * (w && n ? (col[w * a + k] + col[w * b + k] + col[w * c + k]) / 3 : 1);
      s[at + 3] += area;
    }
  }
}
const size = Math.max(...meta.houses.map((h) => h.i)) + 1, out = new Uint8Array(6 * size);      // sqrt of the linear colour: 8 bits are enough for the dark ones
for (const [id, s] of sums) for (const at of [0, 4]) for (let k = 0; k < 3; k++) if (s[at + 3] > 0) out[6 * id + (at ? 3 : 0) + k] = Math.round(255 * Math.sqrt(Math.min(1, s[at + k] / s[at + 3])));
writeFileSync(join(ROOT, 'web/src/territory/farColors.json'), JSON.stringify({ version: meta.version, rgb: Buffer.from(out).toString('base64') }) + '\n');
console.log(`${sums.size} of ${size} houses`, [1, 500, 4891].map((h) => [...out.slice(6 * h, 6 * h + 6)].join(' ')));
