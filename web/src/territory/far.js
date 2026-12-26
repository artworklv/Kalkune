// The far layer (town_far.glb): the ground, the houses, the fence and the tree lines of each tile, while the tile is not loaded.
import { createPack } from '../pack.js';
import { withoutCity, withoutSite } from './citySide.js';
import { layerOf, numberOf } from './materials.js';
import { readTile } from './readTile.js';
import { normals, packed, surfaces } from './surface.js';

const WHAT = { k16_treeline: 'wood', k16_town_fence_far: 'fence' };

/** @param {{ url: string, site: number[] }} msg   `site`: the rectangle of the site */
export async function buildFar(msg, get) {
  const { meshes } = await readTile(await get(msg.url)), tiles = new Map(), pack = createPack();
  for (const m of meshes) {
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
