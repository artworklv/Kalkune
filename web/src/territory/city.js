// The city on the other bank of the Daugava (city.glb, city/): the houses, the ground, the crowns and the lights.
import { createPack } from '../pack.js';
import { readTile } from './readTile.js';
import { packed, surfaces } from './surface.js';

/** The transforms of a MultiMesh for the rows [x, y, z, size] in dm. */
function rowsOf(rows, first, count) {
  const out = new Float32Array(12 * count);
  for (let i = 0; i < count; i++) {
    const [x, y, z, s] = [0, 1, 2, 3].map((k) => rows[4 * (first + i) + k] / 10);
    out[12 * i] = out[12 * i + 5] = out[12 * i + 10] = s;
    out[12 * i + 3] = x; out[12 * i + 7] = y; out[12 * i + 11] = z;
  }
  return out;
}

const CELL = 100;      // m
/** The squares [x, z] of CELL metres with a corner of these triangles: the game does not draw near what is all behind its far plane. */
function squares(boxes) {
  const seen = new Map();
  for (const [x0, z0, x1, z1] of boxes) for (let x = Math.floor(x0 / CELL); x <= x1 / CELL; x++) for (let z = Math.floor(z0 / CELL); z <= z1 / CELL; z++) seen.set(`${x} ${z}`, [x * CELL, z * CELL]);
  return [...seen.values()].flat();
}
/** The triangles over the water: the game cuts the bed of the river away. */
function* triangles(list, water) {
  for (const { pos, idx } of list) for (let i = 0; i < idx.length; i += 3) {
    const at = [idx[i], idx[i + 1], idx[i + 2]], on = (k) => at.map((v) => pos[3 * v + k]);
    if (Math.max(...on(1)) >= water) yield [Math.min(...on(0)), Math.min(...on(2)), Math.max(...on(0)), Math.max(...on(2))];
  }
}

/** @param {{ dir: string }} msg   the directory of the models */
export async function buildCity(msg, get) {
  const [glb, json, bin, ground] = await Promise.all(['city.glb', 'city/city.json', 'city/city.bin', 'city/ground.webp'].map((n) => get(`${msg.dir}/${n}`)));
  const meta = JSON.parse(new TextDecoder().decode(json)), { meshes } = await readTile(glb), pack = createPack(), rows = new Int32Array(bin);
  const land = meshes.filter((m) => m.material === 'city_ground' || m.name === 'ground'), houses = meshes.filter((m) => !land.includes(m));
  for (const m of houses) { m.facade = m.uv1; m.storeys = m.uv2; m.uv1 = Float32Array.from({ length: 2 * m.fid.length }, (_, k) => (k % 2 ? 0 : m.fid[k / 2])); }
  const custom = (m, v, out, at) => { if (m.facade) out.set([m.facade[2 * v], m.facade[2 * v + 1], m.storeys[2 * v], m.storeys[2 * v + 1]], at); };
  const put = (layer, list) => surfaces(list, custom, { width: 4, uv2: true }).map((p) => packed(pack, layer, p));
  const lights = (first, count) => squares(Array.from({ length: count }, (_, i) => { const [x, z] = [rows[4 * (first + i)] / 10, rows[4 * (first + i) + 2] / 10]; return [x, z, x, z]; }));
  // the water: its rings [x, z, …] as they are, the game makes the triangles
  return pack.finish({
    surfaces: [...put('house', houses), ...put('ground', land)], square: CELL, ground_at: squares(triangles(land, meta.water)), ground: pack.add(new Uint8Array(ground)), water: meta.water, box: meta.box, river: meta.river, rings: meta.rings,
    trees: { n: meta.trees, at: lights(0, meta.trees), rows: pack.add(rowsOf(rows, 0, meta.trees)) }, lamps: { n: meta.lamps, at: lights(meta.trees, meta.lamps), rows: pack.add(rowsOf(rows, meta.trees, meta.lamps)) },
    beacons: { n: meta.beacons, at: lights(meta.trees + meta.lamps, meta.beacons), rows: pack.add(rowsOf(rows, meta.trees + meta.lamps, meta.beacons)) },
  });
}
