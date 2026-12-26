// Downloads a model and makes it readable for Godot, away from the thread of the game.
import { flattenGlb } from './flattenGlb.js';
import { buildCurtains } from './curtains.js';
import { buildLamps } from './lamps.js';
import { buildPlants } from './plants.js';
import { buildSite } from './site.js';
import { unpackGlb } from './unpackGlb.js';
import { weatherNoise } from './weatherNoise.js';

const get = async (url) => {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url}: ${res.status}`);
  return res;
};
const buffer = async (url) => (await get(url)).arrayBuffer();
const MAKE = {
  flat: async (url) => flattenGlb(await buffer(url)),
  scene: async (url) => unpackGlb(await buffer(url)),
  raw: buffer,
  // `url` of the next ones = the directory of the models
  noise: async () => weatherNoise(),
  lamps: async (url) => buildLamps(await (await get(`${url}/k16_meta.json`)).json(), await (await get(`${url}/kvartal.json`)).json()),
  curtains: async (url) => buildCurtains(await (await get(`${url}/k16_meta.json`)).json(), (name) => buffer(`${url}/curtains/${name}`)),
  plants: async (url) => buildPlants((name) => buffer(`${url}/${name}`)),
  site: async (url) => {
    const [k16, kvartal, meta, kv] = await Promise.all([buffer(`${url}/k16.glb`), buffer(`${url}/kvartal.glb`), get(`${url}/k16_meta.json`), get(`${url}/kvartal.json`)]);
    return buildSite(k16, kvartal, await meta.json(), await kv.json());
  },
};

self.onmessage = async ({ data: { id, url, how } }) => {
  try {
    const bytes = await MAKE[how](url);
    self.postMessage({ id, bytes }, [bytes]);
  } catch (e) {
    self.postMessage({ id, error: String(e?.message ?? e) });
  }
};
