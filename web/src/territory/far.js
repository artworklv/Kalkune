// The far layer (town_far.glb): the ground, the houses, the fence and the tree lines of each tile, while the tile is not loaded.
import COLORS from './farColors.json';      // tools/far_colors.mjs
import { createPack } from '../pack.js';
import { withoutCity, withoutSite } from './citySide.js';
import { layerOf, numberOf } from './materials.js';
import { readTile } from './readTile.js';
import { normals, packed, surfaces } from './surface.js';

const WHAT = { k16_treeline: 'wood', k16_town_fence_far: 'fence' };

const PLAIN = 'k16_town_far', ROOF = /^k16_town_roof_/, SAND = [0.624, 0.546, 0.381], GREY = [0.176, 0.176, 0.176];
/**
 * A wall or a roof of the far layer gets the mean colour of its house. In the file all walls have one pale sand and all roofs are grey
 * metal or slate: a street changed its colours at the moment when its tile came.
 */
export function paint(m, colors) {
  const roof = ROOF.test(m.material);
  if (!m.fid || (m.material !== PLAIN && !roof)) return m;
  const col = new Float32Array(m.pos.length);
  for (let v = 0; v < m.fid.length; v++) {
    const o = 6 * m.fid[v] + (roof ? 3 : 0), c = colors.subarray(o, o + 3), known = c.length === 3 && c.some((x) => x > 0);
    for (let k = 0; k < 3; k++) col[3 * v + k] = known ? (c[k] / 255) ** 2 : (roof ? GREY : SAND)[k];
  }
  return { ...m, material: PLAIN, col };
}

/** @param {{ url: string, site: number[] }} msg   `site`: the rectangle of the site */
export async function buildFar(msg, get) {
  const { meshes } = await readTile(await get(msg.url)), tiles = new Map(), pack = createPack(), colors = Uint8Array.from(atob(COLORS.rgb), (c) => c.charCodeAt(0));
  for (const mesh of meshes) {
    const m = paint(mesh, colors);
    const [, key] = /^far_(?:ground|houses|fence|treeline)_(\d+_\d+)$/.exec(m.path.find((n) => n.startsWith('far_')) ?? '') ?? [];
    if (!key) throw new Error(`far object without a tile: ${m.path}`);
    m.idx = withoutCity(m.pos, m.idx, WHAT[m.material]);
    if (m.material === 'k16_treeline') m.idx = withoutSite(m.pos, m.idx, msg.site);      // its own trees stand there
    if (!m.idx.length) continue;
    m.nor ??= normals(m);
    if (!tiles.has(key)) tiles.set(key, new Map());
    const own = layerOf(m.material), layer = own === 'treeline' || own === 'river' ? own : 'far', by = tiles.get(key);
    if (!by.has(layer)) by.set(layer, []);
    by.get(layer).push(m);
  }
  // material, house, storey height, storeys; uv2 = length of the facade, distance of the windows
  const custom = (m, v, out, at) => { out[at] = Math.max(0, numberOf(m.material)); out[at + 1] = m.fid?.[v] ?? 0; out[at + 2] = m.uv2?.[2 * v] ?? 0; out[at + 3] = m.uv2?.[2 * v + 1] ?? 0; };
  return pack.finish({
    tiles: [...tiles].map(([key, by]) => ({ key: key.replace('_', ','), surfaces: [...by].flatMap(([layer, list]) => surfaces(list, custom, { width: 4, uv2: true, pieces: false }).map((p) => packed(pack, layer, p))) })),
  });
}
