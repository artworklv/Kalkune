// The files of the territory: which one, from where. web/tiles.json (docs/tiles.md) names each streamed file with the hash of its
// content, and it is a part of this script: a page that was opened before a release goes on with the files that fit it.
import INDEX from '../../tiles.json';
import { buildCity } from './city.js';
import { buildFar } from './far.js';
import { buildParts } from './parts.js';
import { buildChunk, buildSiteRoads, buildTile } from './tile.js';

const CHUNK = 32;      // m: the square of an interior

/** The address of 'detail/d_9_4.glb' in the store `base`: <base>/files/d_9_4.<hash>.glb. */
export function address(base, name) {
  const mark = INDEX.files[name];
  if (!mark) throw new Error(`${name} is not in tiles.json`);
  const file = name.slice(name.lastIndexOf('/') + 1), dot = file.lastIndexOf('.');
  return `${base}/files/${file.slice(0, dot)}.${mark.split(' ')[0]}${file.slice(dot)}`;
}

/**
 * What the game asks for by name: `parts`, `far`, `city`, `site`, `tile/<i>_<j>`, `chunk/<house>_<n>`.
 * @param {{ models: string, host?: string, get: (url: string) => Promise<ArrayBuffer> }} o
 */
export function createStore({ models, host = INDEX.host, get }) {
  const json = async (name) => JSON.parse(new TextDecoder().decode(await get(`${models}/${name}`)));
  let ready = null;
  const load = async () => {
    const [meta, catalog, water] = await Promise.all(['town_meta.json', 'detail.json', 'water.json'].map(json)), have = new Set(meta.houses.map((h) => h.i));
    // house -> [first room, first pane] in the whole territory; a house that is not in the tiles any more is left out
    const bases = new Map();
    let r = 0, p = 0;
    for (const [id, [rooms, panes]] of Object.entries(catalog.houses)) {
      if (!have.has(+id)) continue;
      bases.set(+id, [r, p]);
      r += rooms;
      p += panes;
    }
    bases.sizes = [[r, p]];
    return { meta, catalog, water: new Set(water.tiles), bases };
  };
  /** The files of a tile. */
  const plan = ({ meta, catalog, water, bases }, i, j) => {
    const T = meta.tiles, key = `${i},${j}`, d = catalog.tiles[key];
    return {
      i, j, url: `${host}/${meta.version}/t_${i}_${j}.glb`, tile: { x0: T.x0 + T.size * i, z0: T.z0 + T.size * j, size: T.size },
      detail: d ? { url: address(host, `detail/d_${i}_${j}.glb`), drop: d.drop, clear: d.clear ?? [], bases: new Map(d.drop.filter((id) => bases.has(id)).map((id) => [id, bases.get(id)])) } : null,
      water: water.has(key) ? address(host, `water/w_${i}_${j}.glb`) : null,
    };
  };
  return {
    async files(i, j) {
      const { url, detail, water } = plan(await (ready ??= load()), i, j);
      return [url, detail?.url, water].filter(Boolean);
    },
    async build(name) {
      const [what, rest = ''] = name.split('/'), [a, b] = rest.split('_').map(Number), index = await (ready ??= load().catch((e) => { ready = null; throw e; }));
      const { meta, bases } = index, S = meta.site;
      switch (what) {
        case 'parts': return buildParts({ town: `${models}/town_parts.glb`, detail: `${models}/detail_parts.glb`, bases }, get);
        case 'far': return buildFar({ url: `${models}/town_far.glb`, site: S }, get);
        case 'city': return buildCity({ dir: models }, get);
        case 'site': return buildSiteRoads({ url: `${models}/site_roads.glb`, ground: (await json('k16_meta.json')).ground, tile: { x0: S[0], z0: S[1], size: Math.max(S[2] - S[0], S[3] - S[1]) } }, get);
        case 'tile': return buildTile(plan(index, a, b), get);
        case 'chunk': {
          const h = meta.houses.find((x) => x.i === a);
          return buildChunk({ url: address(host, `detail/n_${a}_${b}.glb`), tile: { x0: h.c[0] - CHUNK / 2, z0: h.c[1] - CHUNK / 2, size: CHUNK }, bases: new Map([[a, bases.get(a)]]) }, get);
        }
        default: throw new Error(`nothing has the name ${name}`);
      }
    },
  };
}
