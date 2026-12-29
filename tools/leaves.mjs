#!/usr/bin/env bun
// Doors that break in the web build, without a server (#190): each kind of a leaf with each kind of the dead, from both sides. LOOK at the pictures.
// --cost: the frame times before, during and after a break in the same view, by turns.
//   leaves.mjs --profile <dir of agent_queue.py> --tiles <dir> [--out <dir>] [--only <a pattern of the name>] [--cost] [--data <doors.json of the server>]
import { mkdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, tiles: { type: 'string' }, out: { type: 'string', default: 'build/leaves' }, only: { type: 'string', default: '' }, cost: { type: 'boolean' }, web: { type: 'string', default: join(ROOT, 'build/web') },
  data: { type: 'string', default: join(ROOT, '../kalkune-16-server/data/doors.json') } } });
mkdirSync(o.out, { recursive: true });
const all = JSON.parse(readFileSync(o.data, 'utf8')), KINDS = { walker: 0, fat: 2, crawler: 3, brute: 7, glutton: 9 }, NEED = { brute: [1, 2], glutton: [2, 3] };
/** The door of a kind that is nearest to house 16. */
const pick = (list, test) => Object.entries(list).filter(([, r]) => r && test(r)).sort(([, a], [, b]) => Math.hypot(a[0] - 24, a[2]) - Math.hypot(b[0] - 24, b[2]))[0];
const SCENES = [];
for (const [name, town, test, kind, far = 2.6, crew = 1, from = -1] of [
  ['flat', false, (r) => r[7] === 5, 'walker'], ['flat-hall', false, (r) => r[7] === 5, 'walker', 3, 3, 1], ['flat-brute', false, (r) => r[7] === 5, 'brute'], ['flat-crawler', false, (r) => r[7] === 5, 'crawler'],
  ['steel', false, (r) => r[7] === 7 && r[8] === 1, 'walker'], ['steel-yard', false, (r) => r[7] === 7 && r[8] === 1, 'fat', 4, 2, 1], ['steel-brute', false, (r) => r[7] === 7 && r[8] === 1, 'brute'],
  ['town-room', true, (r) => r[7] === 4, 'walker'], ['town-street', true, (r) => r[7] === 6, 'walker', 4, 3, 1], ['town-street-10m', true, (r) => r[7] === 6, 'walker', 10, 3, 1], ['town-street-25m', true, (r) => r[7] === 6, 'walker', 25, 3, 1],
  ['town-steel', true, (r) => r[7] === 7 && r[8] === 1, 'walker', 4, 2, 1], ['town-glutton', true, (r) => r[7] === 6, 'glutton', 4, 1, 1], ['garage', false, (r) => r[8] === 2, 'walker', 5, 1, 1]]) SCENES.push({ name, town, test, kind, far, crew, from });

const server = serve(o.web, { tiles: o.tiles });
const page = await open(`http://127.0.0.1:${server.port}/?debug&pipelines&server=ws://127.0.0.1:9${o.tiles ? `&tiles=http://127.0.0.1:${server.port}/town` : ''}`, { profile: o.profile, size: [1280, 720], expected: /Navigation|no server at/ });
const gd = (code) => page.eval(`k16(${JSON.stringify(code)})`), net = 'module("net")', zombies = 'module("zombies")';
const emit = (ev) => gd(`${net}.event.emit(str_to_var(${JSON.stringify(JSON.stringify(ev))}))`), now = async () => +(await gd(`${net}.server_time()`));
let id = 100, rev = 1;

async function scene({ name, town, test, kind, far, crew, from }) {
  const found = pick(town ? all.town : all.site, test);
  if (!found) return console.log(name, 'no such door');
  const [d, [x, y, z, ax, az, , , need0, class_]] = found, heavy = NEED[kind]?.[class_ ? 1 : 0], need = heavy ?? need0;
  await gd(`${zombies}.clear()`);
  await gd(`module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)`);
  if (town) {
    await gd(`player.place(Vector3(${x}, ${y + 1}, ${z}), 0.0)`);
    await page.until(async () => (await gd(`module("territory").houses.doors.has(${d})`)) === 'true', 60000).catch(() => console.log(name, 'its tile does not come'));
    await Bun.sleep(2500);
  }
  // the dead stand on the side with more room if it is a door of the street, the player looks from the side `from` (1 = theirs)
  const room = async (k) => +(await gd(`world.ray(Vector3(${x + az * k * 0.4},${y + 1.2},${z - ax * k * 0.4}),Vector3(${x + az * k * 30},${y + 1.2},${z - ax * k * 30}),1).get("position",Vector3(${x + az * k * 30},0,${z - ax * k * 30})).distance_to(Vector3(${x},${y + 1.2},${z}))`));
  const [a, b] = [await room(1), await room(-1)], side = (a > b) === (from === 1) ? 1 : -1, k = side * from, r = Math.min(far, Math.max(0.9, (k === 1 ? a : b) - 0.4)), aside = Math.min(0.32 * r, 1.4);
  const px = x + az * k * r + ax * aside * (from === 1 ? 1 : 0), pz = z - ax * k * r + az * aside * (from === 1 ? 1 : 0), yaw = Math.atan2(px - x, pz - z);
  await gd(`player.place(Vector3(${px},${y + 0.05},${pz}),${yaw})`);
  await gd(`player.set("pitch",${-0.45 / Math.max(r, 1.2)})`);
  await gd('player.camera.set_cull_mask_value(2, false)');
  await Bun.sleep(900);
  const count = async () => { await page.eval('(kalkune.pipelines.start(), 0)'); await page.frames(4); return JSON.parse(await page.eval('JSON.stringify(kalkune.pipelines.stop())')); };
  if (o.cost) return cost({ name, d, x, y, z, ax, az, side, need, town });
  const list = Array.from({ length: crew }, () => id++), stand = heavy ? 1.1 : kind === 'crawler' ? 0.75 : 0.64;
  await emit({ t: 'zspawn', z: list.map((n, i) => ({ id: n, k: KINDS[kind], v: (n * 37) % 256, p: [x + az * side * (i ? 1.04 : stand) + ax * (i === 1 ? 0.62 : i ? -0.62 : 0), y, z - ax * side * (i ? 1.04 : stand) + az * (i === 1 ? 0.62 : i ? -0.62 : 0)],
    yaw: Math.atan2(az * side, -ax * side), hp: 100, max: 100, lost: kind === 'crawler' ? 24 : 0, how: 0, own: 0 })) });
  for (const n of list) await gd(`${zombies}.all[${n}].set("mode", 4)`);
  await Bun.sleep(400);
  const first = await count(), whole = first.count, at = (await now()) + 1.4, step = 0.75, files = [];
  const state = (dmg, more) => ({ t: 'breach', d: +d, ...(town && { town: true }), rev: rev++, dmg, need, crew: list, left: 2, side, ...more });
  await emit(state(0, { at }));
  const shoot = async (t) => { while ((await now()) < t) await Bun.sleep(3); const f = join(o.out, `_${files.length}.png`); await page.shot(f); files.push(f); };
  await shoot(at - 0.9);
  let most = 0, more = [];
  for (let n = 1; n <= need; n++) {
    await shoot(at + step * (n - 1) - 0.12);
    while ((await now()) < at + step * (n - 1)) await Bun.sleep(2);
    if (n < need) await emit(state(n, { at: at + step * n })); else await emit(state(n, { crew: [], broken: true }));
    await shoot(at + step * (n - 1) + 0.03);
    if (n < need) { const c = await count(); if (c.count > most) { most = c.count; more = c.list; } }
  }
  for (const t of [0.25, 0.6, 1.2]) await shoot(at + step * (need - 1) + t);
  console.log(`${name}: ${whole} pipelines with the whole leaf, ${(await count()).count} when it is broken, ${most} between`);
  const key = ({ program, vertices, targets, mode }) => JSON.stringify([mode, program, vertices, targets]), had = new Set(first.list.map(key));
  for (const l of more) if (!had.has(key(l))) console.log('   new:', l.draws, l.source, key(l).slice(0, 260));
  await Bun.$`magick montage ${files} -crop 820x600+230+80 +repage -resize 520x -tile 5x -geometry +2+2 -quality 82 ${join(o.out, `${name}.webp`)}`;
  console.log(name, d, `${need} blows`, JSON.stringify(JSON.parse(await page.eval(`(kalkune.debug('{}'), kalkune.answer)`)).stats.zombies.doors));
  await emit({ t: 'rebuild', h: 0, items: [], by: 1 });
  if (town) await emit({ t: 'treset' });
}
/** The same view, 8 times by turns: 3 walkers at a whole leaf, then while it breaks, then at the fallen one. */
async function cost({ name, d, x, y, z, ax, az, side, need, town }) {
  const rows = { whole: [], breaks: [], fallen: [], longest: [] }, mean = (l) => l.reduce((a, b) => a + b, 0) / l.length;
  for (let turn = 0; turn < 8; turn++) {
    const crew = [id++, id++, id++];
    await emit({ t: 'zspawn', z: crew.map((n, i) => ({ id: n, k: 0, v: (i * 37) % 256, p: [x + az * side * 1.04 + ax * (i - 1) * 0.6, y, z - ax * side * 1.04 + az * (i - 1) * 0.6], yaw: Math.atan2(az * side, -ax * side), hp: 100, max: 100, lost: 0, how: 0, own: 0 })) });
    for (const n of crew) await gd(`${zombies}.all[${n}].set("mode", 4)`);
    await Bun.sleep(700);
    rows.whole.push(mean(await page.frames(200)));
    const at = (await now()) + 0.9, state = (dmg, more) => ({ t: 'breach', d: +d, ...(town && { town: true }), rev: rev++, dmg, need, crew, left: 2, side, ...more });
    await emit(state(0, { at }));
    const all = [];
    for (let n = 1; n <= need; n++) {
      while ((await now()) < at + 0.75 * (n - 1)) await Bun.sleep(2);
      await emit(n < need ? state(n, { at: at + 0.75 * n }) : state(n, { crew: [], broken: true }));
      all.push(...await page.frames(60));
    }
    rows.breaks.push(mean(all)); rows.longest.push(Math.max(...all));
    await Bun.sleep(1200);
    rows.fallen.push(mean(await page.frames(200)));
    await gd(`${zombies}.clear()`);
    await emit(town ? { t: 'treset' } : { t: 'rebuild', h: 0, items: [], by: 1 });
    await Bun.sleep(500);
  }
  for (const [k, l] of Object.entries(rows)) { l.sort((a, b) => a - b); console.log(name, k.padEnd(8), 'median', l[l.length >> 1].toFixed(2), 'ms; all', l.map((v) => v.toFixed(2)).join(' ')); }
}
try {
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await gd(`${net}.playout.arrive(1000.0, Engine.get_singleton("Time").get_ticks_usec() / 1000000.0)`);
  await gd(`${zombies}.horde.load_models()`);
  await page.until(async () => (await gd(`${zombies}.horde.ready_to_draw`)) === 'true', 120000);
  await gd(`${net}.set("my_id", 0)`);
  for (const s of SCENES.filter((s) => new RegExp(o.only).test(s.name))) await scene(s);
  for (const [kind, text] of page.log) if (/ERROR|exception/i.test(`${kind} ${text}`)) console.log(kind, text.slice(0, 300));
} finally {
  page.close();
  server.stop(true);
}
