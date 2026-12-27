#!/usr/bin/env bun
// Frame times and pictures of the same places in this game and in the old one, with the same way of measuring:
//   speed.mjs --profile <dir of agent_queue.py> [--old <web/dist of the old game>] [--runs 3] [--only "yard noon"] [--shots <dir>]
// The time is between two frames of the page, without a limit of the display rate. It has the work of all programs of the machine in it.
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, old: { type: 'string' }, runs: { type: 'string', default: '3' }, only: { type: 'string', multiple: true, default: [] }, shots: { type: 'string' } } });
// hour, place of the feet, yaw, pitch, the switch of a lamp that must be on
const TILES = (await Bun.file(join(ROOT, 'web/tiles.json')).json()).host;
const PLACES = {
  'yard noon': [12, [24, -0.93, -9], Math.PI, 0], 'yard night': [21, [24, -0.93, -9], Math.PI, 0], 'flat night': [21, [0.7, 0.03, 5], 3.6, -0.05, 2],
  'stair night': [21, [8, 2.88, 4.2], 0, 0], 'park noon': [12, [44, -0.67, 36], 3.9, 0], 'pond noon': [12, [29.5, -1.37, -17], 0, 0],
  'street lamp Griva': [21, [-1993.5, -20, -1019], 0.785, 0.25],
};
const NEW = {
  url: (port) => `http://127.0.0.1:${port}/?debug&server=ws://127.0.0.1:9`,
  ready: (p) => p.log.some(([, text]) => /site: ready/.test(text)),
  async go(p, [hour, at, yaw, pitch, lamp]) {
    const run = (c) => p.eval(`k16(${JSON.stringify(c)})`);
    await run(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
    await run(`player.place(Vector3(${at}),${yaw})`);
    await run(`player.set("pitch",${pitch})`);
    if (lamp !== undefined && await run(`module("lamps").units[${lamp}].on`) !== 'true') await run(`module("lamps").use_switch(${lamp})`);
  },
};
const OLD = {
  url: (port) => `http://127.0.0.1:${port}/?debug&server=ws://127.0.0.1:9&town=${TILES}`,
  ready: (p) => p.eval('!!window.k16 && k16.shaders().pending === 0'),
  async go(p, [hour, at, yaw, pitch, lamp]) {
    await p.eval(`k16.env.setEnv({hour:${hour},rate:0,weather:0},true);k16.place(${at},${yaw});k16.look(${yaw},${pitch});${lamp === undefined ? '' : `if(!k16.lights.units[${lamp}].on)k16.lights.toggle(${lamp});`}0`);
  },
};
const rows = {};
if (o.shots) mkdirSync(o.shots, { recursive: true });
for (const [name, game, root] of [['new', NEW, join(ROOT, 'build/web')], ...(o.old ? [['old', OLD, o.old]] : [])]) {
  for (let run = 0; run < +o.runs; run++) {
    const server = serve(root), began = Date.now(), page = await open(game.url(server.port), { profile: o.profile });
    try {
      await page.until(() => game.ready(page), 600000);
      console.log(name, 'run', run + 1, 'ready after', ((Date.now() - began) / 1000).toFixed(1), 's');
      await Bun.sleep(5000);
      for (const [place, how] of Object.entries(PLACES)) {
        if (o.only.length && !o.only.includes(place)) continue;
        await game.go(page, how);
        await Bun.sleep(how[1][0] < -500 ? 12000 : 3500);      // the tiles of the map load
        if (how[1][0] < -500) { await game.go(page, how); await Bun.sleep(1500); }
        const t = await page.frames(250);
        ((rows[place] ??= {})[name] ??= []).push([t[125], t[237]]);
        if (o.shots && run === 0) await page.shot(join(o.shots, `${name}-${place.replaceAll(' ', '-')}.png`));
      }
      for (const [kind, text] of page.log) if (['error', 'exception'].includes(kind)) console.log(name, kind, text.slice(0, 300));
    } finally { page.close(); server.stop(true); await Bun.sleep(1500); }
  }
}
const cell = (list) => list ? list.map(([m, p]) => `${m.toFixed(1)}/${p.toFixed(1)}`).join('  ') : '-';
console.log('median/p95 in ms of each run');
for (const [place, r] of Object.entries(rows)) console.log(place.padEnd(20), 'new', cell(r.new), ' old', cell(r.old));
