#!/usr/bin/env bun
// Visits all built tiles in the web build (docs/tiles.md): tour.mjs [--profile <dir of agent_queue.py>] [--tiles <dir>] [--only 16,7 …]
// --native: in a run without a page, as the app (native.mjs); it needs no browser and no web build.
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import * as native from './native.mjs';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string', default: process.env.AQ_PROFILE }, tiles: { type: 'string' }, only: { type: 'string', multiple: true, default: [] }, native: { type: 'boolean' } } });
const server = o.native ? null : serve(join(ROOT, 'build/web'), o), url = `http://127.0.0.1:${server?.port}/?debug&server=ws://127.0.0.1:9${o.tiles ? `&tiles=http://127.0.0.1:${server?.port}/town` : ''}`;
const page = o.native ? await native.open({ tiles: o.tiles }) : await open(url, { profile: o.profile });
try {
  await page.ready();
  await page.town({ do: 'tour', tiles: o.only });
  let r;
  await page.until(async () => { r = await page.town({ do: 'rows' }); return !r.running; }, 3600000);
  const faults = page.log.filter(([kind]) => ['error', 'exception', 'warning'].includes(kind));
  writeFileSync(join(ROOT, 'build/tour.json'), JSON.stringify({ rows: r.rows, faults }, null, 1));
  const bad = r.rows.filter((x) => x.fault || x.simple || x.stood + x.afloat !== x.points || x.ready !== x.interiors);
  const sum = (k) => r.rows.reduce((n, x) => n + (x[k] ?? 0), 0);
  console.log(`${r.rows.length} tiles, ${r.rows.length - bad.length} good, ${sum('stood')} of ${sum('points')} falls end on the ground, ${sum('afloat')} in a water, ${sum('ready')} of ${sum('interiors')} interiors load, ${faults.length} lines in the console`);
  for (const x of bad) console.log(JSON.stringify(x));
  for (const f of faults.slice(0, 20)) console.log(f.join(': '));
  process.exitCode = bad.length || faults.length ? 1 : 0;
} finally {
  await page.close();
  server?.stop(true);
}
