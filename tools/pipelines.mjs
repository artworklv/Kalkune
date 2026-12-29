#!/usr/bin/env bun
// Counts the render pipelines of a frame at the places with the most of them (web/src/pipelines.js says why there is a limit): the war with all
// its things in one view, and a slow turn round the place. It counts what the page draws, so any computer can do it.
//   pipelines.mjs --profile <dir of agent_queue.py> [--tiles <dir>] [--only home,manor …] [--list <file>] [--web <dir>]
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { LIMIT } from '../web/src/pipelines.js';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), STEP = 15, FRAMES = 4;
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, tiles: { type: 'string' }, web: { type: 'string', default: join(ROOT, 'build/web') }, list: { type: 'string' }, only: { type: 'string', multiple: true, default: [] } } });
const { sectors } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')), of = (id) => sectors.find((s) => s.id === id);
// the places with the most things in the view (28 of December): the strongpoint, or a breach
const PLACES = [['home', of('home').breach[0].p, 12], ['home', of('home').sp.p, 23], ['manor', of('manor').sp.p, 12], ['jubilejas', of('jubilejas').sp.p, 23], ['tower', of('tower').breach[0].p, 12]];
const server = serve(o.web, { tiles: o.tiles }), url = `http://127.0.0.1:${server.port}/?debug&pipelines&join=Count&look=0&server=ws://127.0.0.1:9${o.tiles ? `&tiles=http://127.0.0.1:${server.port}/town` : ''}`;
const page = await open(url, { profile: o.profile });
const ask = async (c = {}) => JSON.parse(await page.eval(`(kalkune.debug(${JSON.stringify(JSON.stringify(c))}), kalkune.answer)`));
const rows = [];
try {
  await page.until(() => page.eval('!!window.kalkune?.debug'), 600000);
  await page.until(async () => (await ask()).alive, 200000);
  await ask({ run: 'module("menu").resume()' });
  for (const [name, at, hour] of PLACES) {
    if (o.only.length && !o.only.includes(name)) continue;
    await ask({ run: `module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)` });
    await ask({ place: [...at, 0, 0] });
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
