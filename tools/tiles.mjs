#!/usr/bin/env bun
// The territory for the editor and the tests: what the worker of the page answers (web/src/territory/store.js), as files.
//   tiles.mjs <name>...      build/tile/<name>: parts, far, city, site, tile/16_7, chunk/3745_0
//   tiles.mjs                the small set of the tests (SET)
// The tiles come from the host of web/tiles.json (only GET) and stay in build/town. TILES=<directory> takes them from there.
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { basename, dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import INDEX from '../web/tiles.json';
import { createStore } from '../web/src/territory/store.js';
import { CAPS, smallModels } from './textures.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
// the edge of the site, a dense street with open houses, the mill, the sands, the lake, the river bank with the city, the far corner
export const SET = ['parts', 'far', 'city', 'site', 'tile/16_7', 'tile/15_7', 'tile/20_5', 'tile/21_7', 'tile/24_9', 'tile/9_1', 'tile/0_5', 'chunk/4891_0'];

// the models with the small textures of the web build
let made = false;
function small(path) {
  const name = basename(path);
  if (!CAPS[name]) return path;
  if (!made) smallModels();
  made = true;
  return join(ROOT, 'build/models', name);
}

export const store = createStore({
  models: join(ROOT, 'models'), host: process.env.TILES ?? INDEX.host,
  async get(url) {
    const from = url.startsWith('https:') ? join(ROOT, 'build/town', url.slice(INDEX.host.length)) : small(url);
    if (!existsSync(from)) {
      if (from === url) throw new Error(`no ${url}`);
      const res = await fetch(url);
      if (!res.ok) throw new Error(`${url}: ${res.status}`);
      mkdirSync(dirname(from), { recursive: true });
      writeFileSync(`${from}.part`, new Uint8Array(await res.arrayBuffer()));
      renameSync(`${from}.part`, from);
    }
    const b = readFileSync(from);
    return b.buffer.slice(b.byteOffset, b.byteOffset + b.length);
  },
});

export async function write(names) {
  for (const name of names) {
    const to = join(ROOT, 'build/tile', name);
    mkdirSync(dirname(to), { recursive: true });
    writeFileSync(to, new Uint8Array(await store.build(name)));
  }
}

if (import.meta.main) {
  const names = process.argv.slice(2);
  await write(names.length ? names : SET);
}
