// Downloads a model and makes it readable for Godot, away from the thread of the game.
import { buildBody } from './body.js';
import { flattenGlb } from './flattenGlb.js';
import { buildCurtains } from './curtains.js';
import { buildLamps } from './lamps.js';
import { buildPlants } from './plants.js';
import { createDestruction } from './destruction/index.js';
import { buildSite } from './site.js';
import { unpackGlb } from './unpackGlb.js';
import { buildRig } from './zombieRig.js';
import { weatherNoise } from './weatherNoise.js';

const get = async (url) => {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url}: ${res.status}`);
  return res;
};
/** The bytes of a file; the page hears how much of a large one is here. */
async function buffer(url) {
  const res = await get(url), total = +res.headers.get('content-length');
  if (!(total > 1e6)) return res.arrayBuffer();
  const parts = [];
  let got = 0;
  for (const reader = res.body.getReader(); ;) {
    const { done, value } = await reader.read();
    if (done) break;
    parts.push(value);
    self.postMessage({ url, got: got += value.length, total });
  }
  self.postMessage({ url, got: total, total });
  return new Blob(parts).arrayBuffer();
}
let site = null;      // what the destruction needs of the site
let destruction = null;
const MAKE = {
  flat: async (url) => flattenGlb(await buffer(url)),
  scene: async (url) => unpackGlb(await buffer(url)),
  rig: async (url) => buildRig(await buffer(url)),
  raw: buffer,
  noise: async () => weatherNoise(),
  lamps: async (url) => buildLamps(await (await get(`${url}/k16_meta.json`)).json(), await (await get(`${url}/kvartal.json`)).json()),
  curtains: async (url) => buildCurtains(await (await get(`${url}/k16_meta.json`)).json(), (name) => buffer(`${url}/curtains/${name}`)),
  plants: async (url) => buildPlants((name) => buffer(`${url}/${name}`)),
  // `url` = chars_<m or f>.glb: the clips of anims_<m or f>.glb and the looks of chars_meta.json belong to it
  body: async (url) => {
    const [data, more, meta] = await Promise.all([buffer(url), buffer(url.replace('chars_', 'anims_')), get(url.replace(/chars_\w\.glb/, 'chars_meta.json'))]);
    return buildBody(data, more, await meta.json(), /chars_(\w)\.glb/.exec(url)[1]);
  },
  // `url` = the directory of the models
  site: async (url) => {
    const [k16, kvartal, meta, kv, roads, town] = await Promise.all([buffer(`${url}/k16.glb`), buffer(`${url}/kvartal.glb`), get(`${url}/k16_meta.json`), get(`${url}/kvartal.json`), buffer(`${url}/site_roads.glb`), buffer(`${url}/town_parts.glb`)]);
    const [m, q] = [await meta.json(), await kv.json()];
    return buildSite(k16, kvartal, m, q, roads, (bodies) => { site = [m, q, bodies]; }, town);
  },
};

self.onmessage = async ({ data: { id, url, how, ask } }) => {
  try {
    if (ask) destruction ??= createDestruction(...site);
    const bytes = ask ? destruction.ask(JSON.parse(ask)) : await MAKE[how](url);
    self.postMessage({ id, bytes }, [bytes]);
  } catch (e) {
    self.postMessage({ id, error: String(e?.message ?? e) });
  }
};
