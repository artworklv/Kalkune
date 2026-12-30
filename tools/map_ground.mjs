#!/usr/bin/env bun
// The ground of the map of the app against that of the page: the same tiles from game/map/ground.gd and from web/src/mapWorker.js.
//   tools/map_ground.mjs app <dir>       the tiles of the app. It needs a window on a graphics card (a display).
//   tools/map_ground.mjs page <dir>      the tiles of the worker of the page, in a Chromium without a window. Take `chrome` of
//                                        agent_queue.py first; AQ_PROFILE or PROFILE = its profile. WORKER = another file than web/src/mapWorker.js.
//   tools/map_ground.mjs compare <dir> [<dir of pictures>]   the difference of each tile; fails above MOST. With a directory: a picture of each place.
// The tiles: 12 places at all 7 levels with one px for a point of the screen, and 4 of them with two.
import { $ } from 'bun';
import { existsSync, mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { open, serve } from './page.mjs';

const ROOT = resolve(import.meta.dir, '..'), TILE = 512;
// game x, z
export const PLACES = { yard: [30, 5], park: [-100, 40], kalkuni: [137, -235], randene: [-602, 756], lake: [1655, 22], sands: [1210, -363], east_corner: [2640, 153],
  north_corner: [-1669, -1906], wood_rails: [-2600, -512], field: [607, 787], muitas: [-2182, 689], stream: [1724, -692] };
const LEVELS = [-2, -1, 0, 1, 2, 3, 4], TWICE = ['yard', 'lake', 'sands', 'east_corner'];
/** The limits of a tile. MOST = the mean difference of a colour channel, of 255: an area with another colour is above it.
 *  MOST_FAR = the % of the pixels with a channel that differs by more than 32: a thin line that is missing is above it.
 *  Two renderers of the same lines differ a little at each edge: this stays below both (web/test/mapGround.test.mjs, "the measure"). */
export const MOST = 1.5, MOST_FAR = 0.3;

export function tiles() {
  const out = [];
  for (const [name, [x, z]] of Object.entries(PLACES)) for (const ratio of [1, 2]) {
    if (ratio === 2 && !TWICE.includes(name)) continue;
    for (const L of LEVELS) { const side = TILE / 2 ** L; out.push({ name, key: [L, Math.floor(x / side), Math.floor(z / side), ratio] }); }
  }
  return out;
}

/** The difference of two tiles (RGBA bytes): the mean of a channel, and the share of the pixels with a channel that differs by more than 32. */
export function difference(a, b) {
  let sum = 0, far = 0;
  for (let i = 0; i < a.length; i += 4) {
    const d = [Math.abs(a[i] - b[i]), Math.abs(a[i + 1] - b[i + 1]), Math.abs(a[i + 2] - b[i + 2])];
    sum += d[0] + d[1] + d[2];
    far += Math.max(...d) > 32;
  }
  return { mean: sum / (a.length / 4 * 3), far: far / (a.length / 4) };
}

async function app(dir) {
  await Bun.write(join(dir, 'tiles.json'), JSON.stringify(tiles().map((t) => t.key)));
  await $`godot --path ${join(ROOT, 'game')} --script ../tools/map_ground.gd -- tiles ${dir}`;
}

async function page(dir) {
  const web = mkdtempSync(join(tmpdir(), 'k16-map-page-'));
  await $`bun build ${process.env.WORKER ?? join(ROOT, 'web/src/mapWorker.js')} --outdir ${web} --minify --entry-naming mapWorker.js`.quiet();
  await Bun.write(join(web, 'index.html'), '<!doctype html><title>map</title>');
  const raw = join(ROOT, 'build/raw');
  const server = Bun.serve({ port: 0, hostname: '127.0.0.1', fetch: (req) => {
    const path = new URL(req.url).pathname, file = path.startsWith('/models/') ? join(raw, path.slice(8)) : join(web, path === '/' ? 'index.html' : path);
    return existsSync(file) ? new Response(Bun.file(file)) : new Response('no', { status: 404 });
  } });
  const view = await open(`http://127.0.0.1:${server.port}/`, { profile: process.env.AQ_PROFILE ?? process.env.PROFILE });
  try {
    await view.eval(`(() => {
      const worker = new Worker('mapWorker.js', { type: 'module' }), waiting = new Map();
      let last = 0;
      worker.onmessage = ({ data }) => { if (data.id) { waiting.get(data.id)(data); waiting.delete(data.id); } };
      window.ask = (msg) => new Promise((ok, fail) => { waiting.set(++last, (a) => (a.error ? fail(new Error(a.error)) : ok(a.bytes))); worker.postMessage({ ...msg, id: last, base: location.href }); });
      window.tile = async (L, i, k, ratio) => { const from = performance.now(), px = new Uint8Array(await ask({ op: 'tile', L, i, k, n: ${TILE}, ratio })); let s = ''; for (let at = 0; at < px.length; at += 32768) s += String.fromCharCode(...px.subarray(at, at + 32768)); window.took.push(performance.now() - from); return btoa(s); };
      window.took = [];
    })()`);
    const init = await Bun.file(join(dir, 'init.json')).text();
    await view.eval(`ask(${init}).then(() => 1)`);
    for (const { key } of tiles()) await Bun.write(join(dir, `page_${key.join('_')}.rgba`), Buffer.from(await view.eval(`tile(${key})`), 'base64'));
    const took = JSON.parse(await view.eval('JSON.stringify(took.sort((a, b) => a - b))'));
    console.log(`tiles: ${took.length}, ms for one in the worker: median ${took[took.length >> 1].toFixed(1)}, most ${took.at(-1).toFixed(1)}`);
  } finally {
    await view.quit();
    server.stop(true);
    rmSync(web, { recursive: true, force: true });
  }
}

async function compare(dir, pictures) {
  const rows = [];
  let worst = 0, far = 0;
  for (const { name, key } of tiles()) {
    const id = key.join('_'), a = new Uint8Array(await Bun.file(join(dir, `app_${id}.rgba`)).arrayBuffer()), b = new Uint8Array(await Bun.file(join(dir, `page_${id}.rgba`)).arrayBuffer());
    if (a.length !== TILE * TILE * 4 || b.length !== a.length) throw new Error(`${id}: ${a.length} and ${b.length} bytes`);
    const d = difference(a, b);
    worst = Math.max(worst, d.mean); far = Math.max(far, 100 * d.far);
    rows.push({ name, level: key[0], ratio: key[3], mean: +d.mean.toFixed(3), far: +(100 * d.far).toFixed(2) });
  }
  for (const name of Object.keys(PLACES)) for (const ratio of [1, 2]) {
    const mine = rows.filter((r) => r.name === name && r.ratio === ratio);
    if (mine.length) console.log(`${name.padEnd(13)} x${ratio}  mean ${mine.map((r) => r.mean.toFixed(2)).join(' ')}   far % ${mine.map((r) => r.far.toFixed(1)).join(' ')}`);
  }
  const means = rows.map((r) => r.mean).sort((a, b) => a - b);
  console.log(`${rows.length} tiles: the mean difference of a channel is ${means[means.length >> 1]} in the middle and ${worst.toFixed(3)} at most, of 255 (limit ${MOST}). At most ${far.toFixed(2)} % of the pixels of a tile differ by more than 32 (limit ${MOST_FAR} %).`);
  await Bun.write(join(dir, 'difference.json'), JSON.stringify(rows));
  if (pictures) {
    // a place: the page above, the app below, the levels from far to near
    mkdirSync(pictures, { recursive: true });
    const one = (who, key) => ['(', '-size', `${TILE}x${TILE}`, '-depth', '8', join(dir, `${who}_${key.join('_')}.rgba`), '-alpha', 'off', '-resize', '50%', ')'];
    for (const { name } of tiles().filter((t) => t.key[0] === LEVELS[0] && t.key[3] === 1)) {
      const mine = tiles().filter((t) => t.name === name && t.key[3] === 1), row = (who) => ['(', ...mine.flatMap((t) => one(who, t.key)), '+append', ')'];
      await $`magick ${row('page')} ${row('app')} -append -quality 82 ${join(pictures, `${name}.webp`)}`;
    }
  }
  if (!(worst <= MOST && far <= MOST_FAR)) { console.error('The app and the page differ.'); process.exit(1); }
}

if (import.meta.main) {
  const [what, dir, pictures] = process.argv.slice(2);
  if (!dir || !{ app, page, compare }[what]) { console.error('use: tools/map_ground.mjs app|page|compare <dir> [<dir of pictures>]'); process.exit(2); }
  mkdirSync(dir, { recursive: true });
  await { app, page, compare }[what](resolve(dir), pictures && resolve(pictures));
}
