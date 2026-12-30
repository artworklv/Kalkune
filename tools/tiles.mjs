#!/usr/bin/env bun
// The territory for the editor and the tests: what the worker of the page answers (web/src/territory/store.js), as files.
//   tiles.mjs <name>...      build/tile/<name>: parts, far, city, site, tile/16_7, chunk/3745_0
//   tiles.mjs                the small set of the tests (SET)
//   tiles.mjs --serve [<cache> <models>]      a process for game/core/helper.gd: { name } -> { path } or { fault }. The app gives the
//                            directory for what it downloads and its models, which have the small textures (tools/app.sh)
// The tiles come from the host of web/tiles.json (only GET) and stay in build/town. TILES=<directory> takes them from there;
// a tiles.json in that directory is the index of its files (a build that is not released yet). TILES=http://… is another host.
// A file that does not come is asked for again with the rules of the page (web/src/again.js): no network, 5xx, a cut download.
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import INDEX from '../web/tiles.json';
import { createGet } from '../web/src/again.js';
import { createStore } from '../web/src/territory/store.js';
import { smallModels } from './textures.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
// the edge of the site, a dense street with open houses, the mill, the sands, the lake, the river bank with the city, the far corner
export const SET = ['parts', 'far', 'city', 'site', 'tile/16_7', 'tile/15_7', 'tile/20_5', 'tile/21_7', 'tile/24_9', 'tile/9_1', 'tile/0_5', 'chunk/4891_0'];

const SERVE = import.meta.main && process.argv[2] === '--serve', [CACHE, MODELS] = SERVE ? process.argv.slice(3) : [];
const TOWN = join(CACHE ?? join(ROOT, 'build'), 'town');

// the models as in the web build: small textures, tight numbers
let made = false;
function small(path) {
  const name = basename(path);
  if (MODELS || !name.endsWith('.glb') || dirname(path) !== join(ROOT, 'models')) return path;
  if (!made) smallModels();
  made = true;
  return join(ROOT, 'build/models', name);
}

const TILES = process.env.TILES, FAR = /^https?:/, OWN = TILES && !FAR.test(TILES) && join(TILES, 'tiles.json');
if (OWN && existsSync(OWN)) INDEX.files = JSON.parse(readFileSync(OWN, 'utf8')).files;      // store.js reads the same object
const HOST = TILES ?? INDEX.host;

/** The file `to` with the bytes of `url`, whole or not at all. `get` = createGet of web/src/again.js: it asks again. */
export async function download(url, to, get) {
  const bytes = new Uint8Array(await get(url));
  mkdirSync(dirname(to), { recursive: true });
  const part = `${to}.${process.pid}.part`;
  writeFileSync(part, bytes);
  renameSync(part, to);
}

const patient = createGet();
export const store = createStore({
  models: MODELS ?? join(ROOT, 'models'), host: HOST,
  async get(url) {
    const from = FAR.test(url) ? join(TOWN, url.slice(HOST.length)) : small(url);
    if (!existsSync(from)) {
      if (from === url) throw new Error(`no ${url}`);
      await download(url, from, patient);
    }
    const b = readFileSync(from);
    return b.buffer.slice(b.byteOffset, b.byteOffset + b.length);
  },
});

export async function write(names, dir = join(ROOT, 'build/tile')) {
  for (const name of names) {
    const to = join(dir, name);
    mkdirSync(dirname(to), { recursive: true });
    writeFileSync(to, new Uint8Array(await store.build(name)));
  }
}

async function serve() {
  let have = Buffer.alloc(0), n = 0;
  for await (const chunk of Bun.stdin.stream()) {
    have = Buffer.concat([have, chunk]);
    while (have.length >= 4 && have.length >= 4 + have.readUInt32LE(0)) {
      const size = have.readUInt32LE(0), { name } = JSON.parse(have.subarray(4, 4 + size).toString());
      have = have.subarray(4 + size);
      let answer;
      try {
        const bytes = new Uint8Array(await store.build(name));
        // the name of a pack does not tell its version, that of a download does: only the checkout keeps packs
        const path = CACHE ? join(tmpdir(), `kalkune-tile-${process.pid}-${++n}`) : join(ROOT, 'build/tile', name);
        mkdirSync(dirname(path), { recursive: true });
        writeFileSync(path, bytes);
        answer = CACHE ? { path, once: true } : { path };
      } catch (e) {
        answer = { fault: String(e?.message ?? e) };
      }
      const out = Buffer.from(JSON.stringify(answer)), head = Buffer.alloc(4);
      head.writeUInt32LE(out.length);
      process.stdout.write(Buffer.concat([head, out]));
    }
  }
}

if (SERVE) await serve();
else if (import.meta.main) {
  const names = process.argv.slice(2);
  await write(names.length ? names : SET);
}
