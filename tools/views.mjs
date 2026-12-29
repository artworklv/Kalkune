#!/usr/bin/env bun
// Pictures of the web build from given points, for the comparison with photos and for the changelog. The street harness calls it.
//   views.mjs --profile <dir of agent_queue.py> [--tiles <dir>] [--live <address>] <plan.json> <directory>
// plan: [{ name, x, z, yaw, pitch, fov, up }]   `up`: m over the ground (1.63), hour and weather are the same for all: 13:00, overcast
// It writes <name>.webp and fails when a tile does not load, the console has an error or the driver refused a call.
import { mkdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { refused } from './picture.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), EYE = 1.63;
const { values: o, positionals: [plan, dir] } = parseArgs({ allowPositionals: true, options: { profile: { type: 'string', default: process.env.AQ_PROFILE }, tiles: { type: 'string' }, live: { type: 'string' } } });
const views = JSON.parse(readFileSync(plan, 'utf8')), server = o.live ? null : serve(join(ROOT, 'build/web'), o), here = o.live ?? `http://127.0.0.1:${server.port}/`;
mkdirSync(dir, { recursive: true });
// a server that does not exist: nobody joins the game of the players
const page = await open(`${here}?debug&server=ws://127.0.0.1:9${o.tiles && !o.live ? `&tiles=${here}town` : ''}`, { profile: o.profile });
const bad = [];
try {
  await page.ready();
  await page.until(() => page.eval('!!window.k16'));
  const run = (code) => page.eval(`k16(${JSON.stringify(code)})`);
  await page.until(() => page.log.some(([, text]) => /site: ready/.test(text)), 600000);
  await run('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"overcast"}, true, false)');
  for (const layer of ['hud', 'weapons', 'menu']) await run(`module("${layer}").set("visible", false)`);
  for (const v of views) {
    const ask = { do: 'view', x: v.x, z: v.z, yaw: v.yaw, pitch: v.pitch ?? 0, up: v.up ?? EYE };
    try {
      await page.town(ask);
      // the first time the ground is not there: the camera stands at the height 0 until the tile is loaded
      await page.until(async () => { const s = await page.town(ask); return s.ready && s.ground !== null; }, 60000);
      await run(`player.camera.set("fov", ${v.fov ?? 70}.0)`.replace(/(\.\d+)\.0\)/, '$1)'));
      await Bun.sleep(1200);      // the lamps, the grass and the programs of new things
      await Bun.write(join(dir, `${v.name}.webp`), Buffer.from((await page.send('Page.captureScreenshot', { format: 'webp', quality: 80 })).data, 'base64'));
    } catch (e) { bad.push(`${v.name}: ${e.message.slice(0, 200)}`); }
  }
  bad.push(...refused(page).slice(0, 3).map(([, text]) => text.slice(0, 200)));
  bad.push(...new Set(page.log.filter(([kind, text]) => ['error', 'exception'].includes(kind) && !/127\.0\.0\.1:9\b/.test(text)).map(([, text]) => text.slice(0, 300))));
} finally {
  page.close();
  server?.stop(true);
}
console.log(`${views.length} views, ${bad.length} faults`);
for (const b of bad) console.log(`FAULT ${b}`);
process.exitCode = bad.length ? 1 : 0;
