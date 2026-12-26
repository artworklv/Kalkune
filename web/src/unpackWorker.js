// Downloads a model and makes it readable for Godot, away from the thread of the game.
import { flattenGlb } from './flattenGlb.js';
import { unpackGlb } from './unpackGlb.js';

const MAKE = { flat: flattenGlb, scene: unpackGlb, raw: async (b) => b };

self.onmessage = async ({ data: { id, url, how } }) => {
  try {
    const res = await fetch(url);
    if (!res.ok) throw new Error(`${res.status}`);
    const bytes = await MAKE[how](await res.arrayBuffer());
    self.postMessage({ id, bytes }, [bytes]);
  } catch (e) {
    self.postMessage({ id, error: `${url}: ${e?.message ?? e}` });
  }
};
