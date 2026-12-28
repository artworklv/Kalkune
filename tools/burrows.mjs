#!/usr/bin/env bun
// Opens each spot of data/sectors.json once in the web build, in a page without a window and without a server:
//   burrows.mjs --profile <dir of agent_queue.py> --tiles <dir> [--only sidings,manor …] [--shots <dir>] [--data <another list>]
// The middle of each breach place too: it is a hole when players take a sector back (#110). The page itself looks at the ground as in an assault (game/zombies/burrows.gd). Then this tool looks for a roof, a house, water and a slope.
import { mkdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, tiles: { type: 'string' }, only: { type: 'string' }, shots: { type: 'string' }, web: { type: 'string', default: join(ROOT, 'build/web') }, data: { type: 'string', default: join(ROOT, 'data/sectors.json') } } });
const SKY = 3, SLOPE = Math.cos(20 * Math.PI / 180), STEP = 0.45, LAYERS = 1 | 16 | 128;      // the issue #116; the layers of burrows.gd
const { sectors } = JSON.parse(readFileSync(o.data, 'utf8')), wanted = o.only?.split(',');
const server = serve(o.web, { tiles: o.tiles }), origin = `http://127.0.0.1:${server.port}`;
const page = await open(`${origin}/?debug&server=ws://127.0.0.1:9&join=Spots${o.tiles ? `&tiles=${origin}/town` : ''}`, { profile: o.profile, expected: /WARNING: net: / });      // no server is there
const ask = async (c = {}) => JSON.parse(await page.eval(`(kalkune.debug(${JSON.stringify(JSON.stringify(c))}), kalkune.answer)`));
const run = async (code) => (await ask({ run: code })).value;
const number = async (code) => { const v = await run(code), n = Number(v); if (v === '' || Number.isNaN(n)) throw new Error(`${code}: ${v}`); return n; };
const v3 = (p) => `Vector3(${p.join(', ')})`;
let id = 0, spots = 0, places = 0;
const bad = [], middles = [];

/** One breach place: all its spots open at one time. */
async function look(s, b, k) {
  const mid = b.p, sp = s.sp.p, far = Math.hypot(sp[0] - mid[0], sp[2] - mid[2]), at = mid.map((c, i) => c + (sp[i] - c) * 16 / far);
  await ask({ place: [at[0], mid[1] + 6, at[2], Math.atan2(-(mid[0] - at[0]), -(mid[2] - at[2])), -0.25] });
  const all = [...b.spots, [...b.p, b.spots[0][3]]];      // the last one = the middle
  const loaded = all.map((p) => `module("territory").ready_at(${p[0]}, ${p[2]})`).join(' and ');
  await page.until(async () => (await run(loaded)) === 'true', 60000).catch(() => {});
  await Bun.sleep(1200);      // its solids are in the physics after some frames
  const now = await number('module("net").server_time()'), ids = all.map(() => ++id);
  const send = (st, wait) => ask({ call: ['zombies', '_on_event', [{ t: 'burrow', b: all.map((p, i) => ({ id: ids[i], p: p.slice(0, 3), r: 0.7, g: p[3], st, at: now + wait })) }]] });
  await send('sign', 2.5);
  await Bun.sleep(1300);
  const seen = Object.fromEntries((await ask()).stats.zombies.burrows.map((r) => [r[0], r]));
  await send('open', 1.3);
  for (const [i, p] of all.entries()) {
    const middle = i === b.spots.length, [, , place, , checked] = seen[ids[i]], faults = [], up = [p[0], place[1] + 0.3, p[2]];
    if (!checked) faults.push('the page refuses it');
    if (Math.abs(place[1] - p[1]) > STEP) faults.push(`the ground is ${(place[1] - p[1]).toFixed(2)} m off`);
    if (await run(`ray(${v3(up)}, ${v3([up[0], up[1] + SKY, up[2]])}, ${LAYERS}).is_empty()`) !== 'true') faults.push('something is over it');
    const normal = await run(`ray(${v3([p[0], place[1] + 1, p[2]])}, ${v3([p[0], place[1] - 1, p[2]])}).get("normal")`), steep = Number(normal.split(',')[1]);      // "(x, y, z)"
    if (!(steep >= SLOPE)) faults.push(`the slope is ${(Math.acos(steep) * 180 / Math.PI).toFixed(0)}° (${normal})`);
    if (await number(`module("territory").water_depth(${v3(up)}) + module("plants").water_depth(${v3(up)})`) > 0) faults.push('it is in water');
    const room = await run(`module("territory").room_at(${v3([up[0], up[1] + 0.7, up[2]])})`);
    if (!/^(\{\s*\}|<null>|null)$/.test(room) && !/"house": -1/.test(room)) faults.push(`it is in a house: ${room}`);
    if (!middle) spots++;
    if (faults.length) { (middle ? middles : bad).push(1); console.log(`${s.id} ${k} ${middle ? 'middle' : `spot ${i}`} ${p}: ${faults.join(', ')}`); }
  }
  if (o.shots) { mkdirSync(o.shots, { recursive: true }); await Bun.sleep(900); await page.shot(join(o.shots, `${s.id}-${k}.png`)); }
  await ask({ call: ['zombies', 'clear', []] });
  places++;
}

try {
  await page.until(async () => (await page.eval('!!window.kalkune?.debug')) && (await run('module("net").alone')) === 'true', 300000);
  await Bun.sleep(2000);
  await run('module("menu").resume()');
  await run('module("environment").choose({"hour": 12, "weather": 0})');
  await run('module("net").playout.arrive(1000.0, 0.0)');      // a clock, as from a server
  for (const s of sectors) {
    if (wanted && !wanted.includes(s.id)) continue;
    const was = bad.length;
    for (const [k, b] of s.breach.entries()) await look(s, b, k);
    console.log(`${s.id}: ${s.breach.length} places, ${bad.length - was} bad spots`);
  }
  console.log(`${spots} spots at ${places} places, ${bad.length} bad; ${middles.length} bad middles`);
  if (bad.length || !spots) process.exitCode = 1;
} finally {
  page.close();
  server.stop(true);
}
