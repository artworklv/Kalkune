// The ground of the world map for the page: map/ground.js draws the tiles on an OffscreenCanvas.
// In: { id, op: 'init', base, dir, houses, pond, park, trees }, { id, op: 'tile', L, i, k, n, ratio } (loader.js `call`).
// Out: { id, bytes }: the JSON { places, spots, streets, waters, fence }, or the RGBA pixels of a tile; or { id, error }.
import { createGet } from './again.js';
import { createKept } from './kept.js';
import { createGround } from './map/ground.js';

const get = createGet({ kept: createKept({ base: self.location.href, fetch: (...a) => fetch(...a) }), seen: (file) => self.postMessage({ seen: file }) });
let ground = null, ready = null;
onmessage = async ({ data }) => {
  try {
    if (data.op === 'init') {
      ground = createGround({ canvas: (w, h) => new OffscreenCanvas(w, h), load: (name) => get(new URL(`${data.dir}/${name}`, data.base).href) });
      ready = ground.init(data);
    }
    const first = await ready, bytes = data.op === 'init' ? first : ground.tile(data).getContext('2d').getImageData(0, 0, data.n, data.n).data.buffer;
    postMessage({ id: data.id, bytes }, [bytes]);
  } catch (e) {
    postMessage({ id: data.id, error: String(e?.message ?? e) });
  }
};
