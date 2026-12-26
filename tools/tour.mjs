#!/usr/bin/env bun
// Visits all built tiles in the web build (docs/tiles.md): tour.mjs --profile <dir of agent_queue.py> [--tiles <dir>] [--only 16,7 …]
import { writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, tiles: { type: 'string' }, only: { type: 'string', multiple: true, default: [] } } });
const server = serve(join(ROOT, 'build/web'), o), url = `http://127.0.0.1:${server.port}/?debug&server=ws://127.0.0.1:9${o.tiles ? `&tiles=http://127.0.0.1:${server.port}/town` : ''}`;
const page = await open(url, { profile: o.profile });
try {
  await page.ready();
  await page.town({ do: 'tour', tiles: o.only });
  let r;
  await page.until(async () => { r = await page.town({ do: 'rows' }); return !r.running; }, 3600000);
  const faults = page.log.filter(([kind]) => ['error', 'exception', 'warning'].includes(kind));
  writeFileSync(join(ROOT, 'build/tour.json'), JSON.stringify({ rows: r.rows, faults }, null, 1));
  const bad = r.rows.filter((x) => x.fault || x.simple || x.stood !== x.points);
  console.log(`${r.rows.length} tiles, ${r.rows.length - bad.length} good, ${r.rows.reduce((n, x) => n + (x.stood ?? 0), 0)} of ${r.rows.reduce((n, x) => n + (x.points ?? 0), 0)} falls end on the ground, ${faults.length} lines in the console`);
  for (const x of bad) console.log(JSON.stringify(x));
  for (const f of faults.slice(0, 20)) console.log(f.join(': '));
  process.exitCode = bad.length || faults.length ? 1 : 0;
} finally {
  page.close();
  server.stop(true);
}
