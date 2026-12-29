#!/usr/bin/env bun
// The normal and the retro look of the same moment, from the same place (build/web of `tools/build.sh --debug`):
//   retro.mjs --profile <dir of agent_queue.py> --out <dir> [--only roof …] [--lines 270]      pictures, and the numbers of the engine for both
//   retro.mjs … --film retro_film.json                                                        each frame of a film in both looks
// The clock of the page stands still between two frames, so both pictures have the same wind, clouds and light. The run fails when the
// retro look changes what the engine draws: the far plane, the size of the 3D picture (the LOD goes by it), the fog, objects, triangles.
import { mkdirSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string', default: process.env.AQ_PROFILE }, out: { type: 'string' }, only: { type: 'string', multiple: true, default: [] }, lines: { type: 'string', default: '270' }, film: { type: 'string' }, places: { type: 'string', default: join(ROOT, 'tools/retro_places.json') } } });
const OUT = resolve(o.out);
mkdirSync(OUT, { recursive: true });

const CLOCK = `(() => {
  const now = performance.now.bind(performance), raf = window.requestAnimationFrame.bind(window), T = window.__clock = { live: true, at: 0, wait: [] };
  performance.now = () => T.live ? now() : T.at;
  window.requestAnimationFrame = (f) => T.live ? raf((t) => T.live ? f(t) : T.wait.push(f)) : T.wait.push(f);
  T.stop = () => { T.at = now(); T.live = false; };
  T.step = (ms) => { T.at += ms; for (const f of T.wait.splice(0)) f(T.at); };
  T.shot = (ms, name, type, quality) => new Promise((ok, no) => {
    T.step(ms);
    document.querySelector('canvas').toBlob((b) => fetch('/shot/' + name, { method: 'POST', body: b }).then(ok, no), type, quality);
  });
})()`;

const server = Bun.serve({
  port: 0, hostname: '127.0.0.1', maxRequestBodySize: 1 << 28,
  async fetch(req) {
    const path = decodeURIComponent(new URL(req.url).pathname);
    if (path.startsWith('/shot/')) { await Bun.write(join(OUT, path.slice(6)), await req.arrayBuffer()); return new Response('ok'); }
    const file = Bun.file(join(ROOT, 'build/web', path === '/' ? 'index.html' : path));
    return await file.exists() ? new Response(file) : new Response('no', { status: 404 });
  },
});
const page = await open(`http://127.0.0.1:${server.port}/?debug&server=ws://127.0.0.1:9`, { profile: o.profile, size: [1920, 1080], before: CLOCK });
const run = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const look = (set) => run(`module("environment").set_graphics(${JSON.stringify(set)})`);
const frames = async (n, ms = 16) => { for (let i = 0; i < n; i++) { await page.eval(`__clock.step(${ms})`); await Bun.sleep(5); } };
const NUMBERS = {
  far: 'player.camera.far', fov: 'player.camera.fov', picture: 'module("environment").view.size', lod: 'module("environment").view.mesh_lod_threshold',
  fog: 'module("environment").environment.fog_density', objects: 'RenderingServer.get_rendering_info(0)', triangles: 'RenderingServer.get_rendering_info(1)', draws: 'RenderingServer.get_rendering_info(2)',
};
const numbers = async () => Object.fromEntries(await Promise.all(Object.entries(NUMBERS).map(async ([k, code]) => [k, await run(code)])));
const RETRO = { retro: true, retroLines: +o.lines, retroTexels: true, retroDither: true }, NORMAL = { retro: false };

const view = ({ x, z, up = 1.6, yaw = 0, pitch = 0 }) => page.town({ do: 'view', x, z, up, yaw, pitch });
const time = ({ hour = 13, weather = 'clear' }) => run(`module("environment").set_env({"hour":${hour.toFixed(3)},"rate":0.0,"weather":"${weather}"}, true, false)`);

/** The tiles round the camera are there and the programs are made. */
async function settle(place, least = 3000) {
  await view(place);
  const began = Date.now();
  for (let calm = 0; calm < 8 && Date.now() - began < 45000;) {
    await frames(6, 33);
    await view(place);
    await Bun.sleep(150);
    calm = Date.now() - began > least && (await page.town({ do: 'state' })).ready ? calm + 1 : 0;
  }
}

let bad = 0;
try {
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 600000);
  await Bun.sleep(15000);      // zombies, cars and programs load after the start
  for (const hide of ['module("hud")._layer.set_visible(false)', 'module("map")._hud.set_visible(false)', 'module("weapons").hands.set("shown", false)']) await run(hide);
  await look({ dynres: false, scale: 100, aa: true, ssr: true, shadows: true, ao: true, ...NORMAL });
  await page.eval('__clock.stop()');
  if (o.film) {
    const film = await Bun.file(o.film).json();
    let n = 0;
    const began = Date.now();
    for (const shot of film.shots) {
      if (o.only.length && !o.only.includes(shot.name)) continue;
      const count = Math.round(shot.seconds * film.fps), lerp = (a, b, t) => a + (b - a) * t;
      const at = (k) => {
        const s = k * (shot.keys.length - 1), i = Math.min(Math.floor(s), shot.keys.length - 2), t = s - i, p = shot.keys;
        const soft = (f) => { const [a, b, c, d] = [p[Math.max(i - 1, 0)], p[i], p[i + 1], p[Math.min(i + 2, p.length - 1)]].map((q) => q[f]); return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t); };
        return { x: soft('x'), z: soft('z'), y: soft('y'), yaw: soft('yaw'), pitch: soft('pitch') };
      };
      const put = ({ x, y, z, yaw, pitch }) => run(`[player.set("position", Vector3(${x},${base + y - 1.6},${z})), player.camera.set("rotation", Vector3(${pitch},${yaw},0.0))]`);
      await time(shot);
      const first = at(0);      // `y` = above the ground at the first key
      await settle({ ...first, up: first.y });
      const base = (await page.town({ do: 'state' })).ground;
      await run(`module("weapons").hands.set("shown", ${!!shot.gun})`);
      // the way once without pictures: its tiles, houses and programs are there when it is filmed
      for (let i = 0; i <= 12; i++) { await put(at(i / 12)); await frames(10, 33); await Bun.sleep(300); }
      await put(first);
      await frames(40, 33);
      await Bun.sleep(1500);
      for (let i = 0; i < count; i++) {
        const k = i / (count - 1), p = at(shot.linear ? k : lerp(k, k * k * (3 - 2 * k), 0.6));
        await put(p);
        const set = { ...RETRO, ...(shot.steps?.findLast((s) => k >= s.from)?.look ?? {}) };
        await look(NORMAL);
        await page.eval(`__clock.shot(${1000 / film.fps}, '${shot.name}-a-${String(i).padStart(4, '0')}.jpg', 'image/jpeg', 0.96)`);
        await look(set);
        await page.eval(`__clock.shot(0, '${shot.name}-b-${String(i).padStart(4, '0')}.jpg', 'image/jpeg', 0.96)`);
        n++;
      }
      console.log(shot.name, count, 'frames,', ((Date.now() - began) / 1000).toFixed(0), 's');
    }
  } else {
    const rows = [];
    for (const [name, place] of Object.entries(await Bun.file(o.places).json())) {
      if (o.only.length && !o.only.includes(name)) continue;
      await look(NORMAL);
      await time(place);
      await settle(place);
      await frames(30, 33);
      const seen = {};
      // the normal look twice: the world goes on by itself (a lamp of a hall, a zombie), that is no change by the look
      for (const [kind, set] of [['before', NORMAL], ['after', RETRO], ['again', NORMAL]]) {
        await look(set);
        await frames(3, 0);
        if (kind !== 'again') await page.eval(`__clock.shot(0, '${name}-${kind}.png', 'image/png')`);
        seen[kind] = await numbers();
      }
      const other = Object.keys(NUMBERS).filter((k) => seen.before[k] !== seen.after[k] && seen.again[k] !== seen.after[k]);
      if (other.length) bad++;
      rows.push({ name, ...seen, other });
      console.log(name.padEnd(14), other.length ? `CHANGED ${other.map((k) => `${k} ${seen.before[k]} -> ${seen.after[k]}`)}` : 'same', JSON.stringify(seen.before));
    }
    await Bun.write(join(OUT, 'numbers.json'), JSON.stringify(rows, null, 1));
  }
  for (const [kind, text] of page.log) if (['error', 'exception'].includes(kind)) console.log(kind, text.slice(0, 400));
} finally {
  page.close();
  server.stop(true);
}
if (bad) { console.log(`FAILED: the retro look changes what is drawn at ${bad} places`); process.exit(1); }
