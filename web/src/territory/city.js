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

/** @param {{ dir: string }} msg   the directory of the models */
export async function buildCity(msg, get) {
  const [glb, json, bin, ground] = await Promise.all(['city.glb', 'city/city.json', 'city/city.bin', 'city/ground.webp'].map((n) => get(`${msg.dir}/${n}`)));
  const meta = JSON.parse(new TextDecoder().decode(json)), { meshes } = await readTile(glb), pack = createPack(), rows = new Int32Array(bin);
  const land = meshes.filter((m) => m.material === 'city_ground' || m.name === 'ground'), houses = meshes.filter((m) => !land.includes(m));
  for (const m of houses) { m.facade = m.uv1; m.storeys = m.uv2; m.uv1 = Float32Array.from({ length: 2 * m.fid.length }, (_, k) => (k % 2 ? 0 : m.fid[k / 2])); }
  const custom = (m, v, out, at) => { if (m.facade) out.set([m.facade[2 * v], m.facade[2 * v + 1], m.storeys[2 * v], m.storeys[2 * v + 1]], at); };
  const put = (layer, list) => surfaces(list, custom, { width: 4, uv2: true }).map((p) => packed(pack, layer, p));
  // the water: its rings [x, z, …] as they are, the game makes the triangles
  return pack.finish({
    surfaces: [...put('house', houses), ...put('ground', land)], ground: pack.add(new Uint8Array(ground)), water: meta.water, box: meta.box, river: meta.river, rings: meta.rings,
    trees: { n: meta.trees, rows: pack.add(rowsOf(rows, 0, meta.trees)) }, lamps: { n: meta.lamps, rows: pack.add(rowsOf(rows, meta.trees, meta.lamps)) },
    beacons: { n: meta.beacons, rows: pack.add(rowsOf(rows, meta.trees + meta.lamps, meta.beacons)) },
  });
}
