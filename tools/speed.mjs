#!/usr/bin/env bun
// Frame times and pictures of the same places in this game and in the old one, with the same way of measuring:
//   speed.mjs --profile <dir of agent_queue.py> [--old <web/dist of the old game>] [--runs 3] [--only "yard noon"] [--shots <dir>] [--keep-pictures] [--binary <browser>]
// --binary: the browser of another computer (a Mac: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", with ANGLE=metal in the environment).
// The same places in the game without a page: app_speed.mjs.
// A place without its world in the picture gives no number and the tool fails (picture.mjs).
// The time is between two frames of the page, without a limit of the display rate. It has the work of all programs of the machine in it.
import { mkdirSync } from 'node:fs';
import { loadavg } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { check } from './picture.mjs';
import { NEW, OLD, PLACES } from './places.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, old: { type: 'string' }, runs: { type: 'string', default: '3' }, only: { type: 'string', multiple: true, default: [] }, shots: { type: 'string' }, 'keep-pictures': { type: 'boolean' }, binary: { type: 'string' } } });
const rows = {}, bad = [];
if (o.shots) mkdirSync(o.shots, { recursive: true });
// in turn, so that both games meet the same load of the machine
for (let run = 0; run < +o.runs; run++) {
  for (const [name, game, root] of [['new', NEW, join(ROOT, 'build/web')], ...(o.old ? [['old', OLD, o.old]] : [])]) {
    const server = serve(root), began = Date.now(), page = await open(game.url(server.port), { profile: o.profile, ...(o.binary && { binary: o.binary }) });
    try {
      await page.until(() => game.ready(page), 600000);
      console.log(name, 'run', run + 1, 'ready after', ((Date.now() - began) / 1000).toFixed(1), 's, load', loadavg()[0].toFixed(1), page.log.find(([, t]) => t?.startsWith?.('programs:'))?.[1] ?? '');
      await Bun.sleep(18000);      // the zombies and the BTR load after the start: the first place was 1.4 ms too slow with 5 s
      for (const [place, how] of Object.entries(PLACES)) {
        if (o.only.length && !o.only.includes(place)) continue;
        await game.go(page, how);
        await Bun.sleep(how[1][0] < -500 ? 12000 : 3500);      // the tiles of the map load
        if (how[1][0] < -500) { await game.go(page, how); await Bun.sleep(1500); }
        const load = await game.load?.(page), t = await page.frames(250);
        if (o.shots && run === 0) await page.shot(join(o.shots, `${name}-${place.replaceAll(' ', '-')}.png`));
        try { await check(page, name, place, { load, keep: o['keep-pictures'] && run === 0 }); } catch (e) { bad.push(e.message); console.log(e.message); continue; }
        ((rows[place] ??= {})[name] ??= []).push([t[125], t[237]]);
      }
      for (const [kind, text] of page.log) if (['error', 'exception'].includes(kind)) console.log(name, kind, text.slice(0, 300));
    } finally { page.close(); server.stop(true); await Bun.sleep(1500); }
  }
}
const cell = (list) => list ? list.map(([m, p]) => `${m.toFixed(1)}/${p.toFixed(1)}`).join('  ') : '-';
console.log('median/p95 in ms of each run');
for (const [place, r] of Object.entries(rows)) console.log(place.padEnd(20), 'new', cell(r.new), ' old', cell(r.old));
if (bad.length) { console.log(`FAILED: ${bad.length} places without their world`); process.exit(1); }
