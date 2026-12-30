// The territory away from the thread of the game: territory/store.js builds what loader.js asks for.
import { prepare } from './basis.js';
import { createGet } from './again.js';
import { createKept } from './kept.js';
import { createStore } from './territory/store.js';

const get = createGet({ kept: createKept({ base: self.location.href, fetch: (...a) => fetch(...a) }), seen: (file) => self.postMessage({ seen: file }) }), dropped = new Set();
let store = null;

self.onmessage = async ({ data: { id, name, models, host, drop, formats } }) => {
  if (drop) { dropped.add(drop); return; }
  try {
    store ??= createStore({ models, host, get: (url) => get(url, { tries: 4 }) });      // the game asks again by itself for a tile
    if (name === 'parts') await prepare(formats, (file) => get(new URL(file, self.location.href).href));
    const bytes = await store.build(name);
    if (!dropped.has(id)) self.postMessage({ id, bytes }, [bytes]);
  } catch (e) {
    if (!dropped.has(id)) self.postMessage({ id, error: String(e?.message ?? e) });
  }
  dropped.delete(id);
};
