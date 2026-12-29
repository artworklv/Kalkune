#!/usr/bin/env bun
// Counts the render pipelines of a frame at the places with the most of them (web/src/pipelines.js says why there is a limit): the war with all
// its things in one view and walls, and a slow turn round the place. It counts what the page draws, so any computer can do it.
//   pipelines.mjs --profile <dir of agent_queue.py> [--tiles <dir>] [--only home,manor …] [--list <file>] [--web <dir>] [--with none | walls,squad,turrets,wreck: what stands round the player]
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { LIMIT } from '../web/src/pipelines.js';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), STEP = 15, FRAMES = 4;
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, tiles: { type: 'string' }, web: { type: 'string', default: join(ROOT, 'build/web') }, list: { type: 'string' }, only: { type: 'string', multiple: true, default: [] }, with: { type: 'string', default: 'walls,squad' } } });
const { sectors } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')), of = (id) => sectors.find((s) => s.id === id);
// the places with the most things in the view (28 of December): the strongpoint, or a breach
const TURRETS = { rules: { fill_s: 3, repair_s: 6, turn_s: 1, take_s: 2, height: 1.3, spare: 2, same: 2 }, kinds: [[40, 500, 14, 160, 240], [150, 400, 45, 160, 140], [20, 350, 90, 90, 60]].map(([box, health, range, arc, turn]) => ({ box, health, range, arc, turn, every: 1, least: 0.8 })) };
const COST = { repair: 0.5, wreck: 0.4, kinds: [1200, 2400, 3200].map((price) => ({ price, round: 1 })) };
const PLACES = [['home', of('home').breach[0].p, 12], ['home', of('home').sp.p, 23], ['manor', of('manor').sp.p, 12], ['jubilejas', of('jubilejas').sp.p, 23], ['tower', of('tower').breach[0].p, 12], ['darza', of('darza').sp.p, 23]];
const server = serve(o.web, { tiles: o.tiles }), url = `http://127.0.0.1:${server.port}/?debug&pipelines&join=Count&look=0&server=ws://127.0.0.1:9${o.tiles ? `&tiles=http://127.0.0.1:${server.port}/town` : ''}`;
const page = await open(url, { profile: o.profile });
const ask = async (c = {}) => JSON.parse(await page.eval(`(kalkune.debug(${JSON.stringify(JSON.stringify(c))}), kalkune.answer)`));
const rows = [];
const emit = (ev) => ask({ run: `module("net").event.emit(${JSON.stringify(ev)})` });
/** A wall of each kind on each side of the player, a site and the four people of a squad with their store. */
async function defend(name, [x, y, z]) {
  const SACKS = [24, 18, 12, 30], walls = [], people = [];
  for (let i = 0; i < 8; i++) {
    const a = i * Math.PI / 4, k = i % 4;
    walls.push([i + 1, k, x + 4 * Math.sin(a), y, z + 4 * Math.cos(a), a, SACKS[k] * (i === 7 ? 5 : 10), i === 7 ? 15 : SACKS[k], 2, 16]);
  }
  for (let i = 0; i < 4; i++) { const a = i * Math.PI / 2 + 0.4; people.push({ id: 60000 + i, name: 'Ilze', look: [0, 6, 2, 7][i], w: [11, 1, 8, 9][i], p: [x + 2.6 * Math.sin(a), y, z + 2.6 * Math.cos(a)], yaw: a, hp: 160, max: 160, st: 'shoot', sec: name, role: [0, 1, 1, 2][i], pose: [[2, 0, 1, 3][i], i], battles: 4, saves: 0 }); }
  await ask({ run: `module("works").demo(${JSON.stringify(o.with.includes('walls') ? walls : [])})` });
  if (o.with.includes('squad')) await emit({ t: 'folk', list: people });
  if (o.with.includes('turrets')) {      // whole ones of each kind, one that is built, and with `wreck` a wreck, whose smoke needs the particles
    const states = o.with.includes('wreck') ? ['scan', 'scan', 'scan', 'wreck', 'building'] : ['scan', 'scan', 'scan', 'scan', 'building'], rows = states.map((st, i) => { const a = i * Math.PI * 0.4 + 0.2; return { id: 59000 + i, k: i % 3, own: 'Anna', me: true, name: 'A', p: [x + 3.2 * Math.sin(a), y, z + 3.2 * Math.cos(a)], yaw: a, aim: a, hp: st === 'wreck' ? 0 : 200, n: 40, box: 0, heat: 0, mode: 'zombies', st, kills: 0 }; });
    await ask({ run: `module("turrets").take(${JSON.stringify({ t: 'welcome', turrets: rows, turretkinds: TURRETS, prices: { turrets: COST } })})` });
  }
}
try {
  await page.until(() => page.eval('!!window.kalkune?.debug'), 600000);
  await page.until(async () => (await ask()).alive, 200000);
  await ask({ run: 'module("menu").resume()' });
  for (const [name, at, hour] of PLACES) {
    if (o.only.length && !o.only.includes(name)) continue;
    await ask({ run: `module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)` });
    await ask({ place: [...at, 0, 0] });
    await defend(name, at);
    await Bun.sleep(9000);
    const row = { name, hour, most: 0, made: 0, all: new Map() };
    for (let turn = 0; turn < 360; turn += STEP) {
      await ask({ place: [...at, turn * Math.PI / 180, 0] });
      await page.frames(3);
      await page.eval('(kalkune.pipelines.start(), 0)');
      await page.frames(FRAMES);
      const { count, made, list } = JSON.parse(await page.eval('JSON.stringify(kalkune.pipelines.stop())'));
      if (count > row.most) Object.assign(row, { most: count, yaw: turn, list });
      row.made = Math.max(row.made, made);
    }
    for (let i = 0; i < 4; i++) await emit({ t: 'fgone', f: 60000 + i, why: 'left' });
    rows.push(row);
    console.log(`${name.padEnd(10)} ${hour} h: at most ${row.most} pipelines in a view (looking to ${row.yaw}°), limit ${LIMIT}`);
  }
  if (o.list) writeFileSync(o.list, JSON.stringify(rows.map(({ name, hour, list }) => ({ name, hour, list })), null, 1));
  if (rows.some((r) => r.most > LIMIT)) console.log('Too many. docs/modules.md, "Rules of the shaders", says how to have fewer; --list writes them down.');
  process.exitCode = rows.length && rows.every((r) => r.most <= LIMIT) ? 0 : 1;
} finally {
  page.close();
  server.stop(true);
}
