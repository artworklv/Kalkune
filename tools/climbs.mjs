#!/usr/bin/env bun
// Zombies climb out of the ground in the web build, without a server: pictures of each kind and each ground, and the cost of a frame.
//   climbs.mjs --profile <dir of agent_queue.py> --out <dir> [--only <a pattern of the name>] [--cost]
// It sends the events of the server to the page: a burrow with its sign and its break, zombies with the start of their climb.
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { NEW } from './places.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string', default: 'build/climbs' }, web: { type: 'string', default: join(ROOT, 'build/web') }, only: { type: 'string', default: '' }, cost: { type: 'boolean' }, pairs: { type: 'string', default: '8' } } });
mkdirSync(o.out, { recursive: true });
const KINDS = { walker: 0, runner: 1, fat: 2, crawler: 3, maimed: 4, lurker: 5, screamer: 6, brute: 7, siren: 8, glutton: 9 };
const GRASS = [-23.75, 18.25], ASPHALT = [24, -9];
const TIMES = [-0.4, 0.35, 0.9, 1.5, 2.2, 3.0, 3.8, 4.8];
const LONG = [-0.4, 0.5, 1.3, 2.2, 3.4, 4.6, 5.8, 7.0], QUICK = [-0.4, 0.15, 0.35, 0.5, 0.7, 0.9, 1.2, 1.7];
// name: kind of the zombie, ground (module destruction), place, hour, weather, m from the hole, side = the view turns so far round it, zoom = through a sight
const SCENES = [];
for (const [view, side] of [['front', 0.35], ['side', 1.5]]) for (const [light, hour] of [['day', 12], ['night', 23]]) {
  for (const kind of Object.keys(KINDS)) SCENES.push({ name: `${kind}-${view}-${light}`, kind, ground: 0, at: GRASS, hour, far: ['brute', 'glutton', 'siren'].includes(kind) ? 5.5 : 3.6, side, times: ['runner', 'lurker'].includes(kind) ? QUICK : ['fat', 'brute', 'glutton'].includes(kind) ? LONG : TIMES });
}
for (const [light, hour] of [['day', 12], ['night', 23]]) for (const far of [3, 15]) {
  for (const [ground, name] of ['earth', 'asphalt', 'setts', 'slabs', 'concrete', 'gravel', 'sand'].entries()) SCENES.push({ name: `ground-${name}-${far}m-${light}`, kind: 'walker', ground, at: ground ? ASPHALT : GRASS, hour, far, side: 0.5, times: [-1.5, -0.2, 0.5, 1.5, 2.6, 5] });
}
for (const [light, hour, weather] of [['day', 12, 'clear'], ['night', 23, 'clear'], ['fog', 9, 'fog'], ['rain', 14, 'rain']]) SCENES.push({ name: `sight-${light}`, kind: 'walker', ground: 0, at: GRASS, hour, weather, far: 15, side: 0.3, zoom: true, times: TIMES });
// C4 in a hole, one grenade in it, and the second one: seconds after the blast
for (const [light, hour] of [['day', 12], ['night', 23]]) for (const far of [5, 15, 40]) for (const blast of ['c4', 'one', 'two']) {
  SCENES.push({ name: `blast-${blast}-${far}m-${light}`, blast, ground: 0, at: GRASS, hour, far, side: 2.6, times: blast === 'c4' ? [0.06, 0.4, 0.9, 1.5, 2.2, 3.2, 5, 9, 16] : [0.06, 0.4, 0.8, 1.4, 2.5, 6] });
}

const server = serve(o.web), page = await open(NEW.url(server.port), { profile: o.profile, size: [1280, 720], expected: /Navigation|no server at/ });
const gd = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const net = 'module("net")', zombies = 'module("zombies")';
const now = async () => +(await gd(`${net}.server_time()`));
const emit = (ev) => gd(`${net}.event.emit(JSON.parse_string(${JSON.stringify(JSON.stringify(ev))}))`.replace('JSON.parse_string', 'str_to_var'));
const floor = async (x, z) => +(await gd(`world.ray(Vector3(${x},40,${z}),Vector3(${x},-60,${z}),1).position.y`));
let next = 1;
/** A burrow that breaks in `lead` s with a zombie in it, `yaw` = where it looks. */
async function burrow([x, z], { kind, ground, yaw, lead, more = 0 }) {
  const y = await floor(x, z), boss = KINDS[kind] >= 7, at = (await now()) + lead, id = next++;
  const row = { id, p: [x, y, z], r: boss ? 1.4 : 0.7, g: ground, st: 'sign', at };
  await emit({ t: 'burrow', b: [row] });
  await gd(`Engine.get_main_loop().create_timer(${lead}).timeout.connect(${net}.event.emit.bind(str_to_var(${JSON.stringify(JSON.stringify({ t: 'burrow', b: [{ ...row, st: 'open' }] }))})))`);
  const zombie = (up) => ({ id: next++, k: KINDS[kind], v: (next * 37) % 256, p: [x, y, z], yaw, hp: 100, max: 100, lost: kind === 'crawler' ? 24 : kind === 'maimed' ? 2 : 0, how: 1, own: 1, b: id, up });
  const z0 = zombie(at);
  await gd(`Engine.get_main_loop().create_timer(${lead}).timeout.connect(${net}.event.emit.bind(str_to_var(${JSON.stringify(JSON.stringify({ t: 'zspawn', z: [z0] }))})))`);
  return { at, y, id: z0.id, row };
}
try {
  await page.until(() => NEW.ready(page), 240000);
  await gd(`${net}.playout.arrive(1000.0, Engine.get_singleton("Time").get_ticks_usec() / 1000000.0)`);
  await gd(`${zombies}.horde.load_models()`);
  await page.until(async () => (await gd(`${zombies}.horde.ready_to_draw`)) === 'true', 120000);
  await gd(`${net}.set("my_id", 0)`);
  await gd('module("weapons").set("always_active", true)');      // no mouse is in this browser
  if (o.cost) await cost();
  else for (const s of SCENES.filter((s) => new RegExp(o.only).test(s.name))) await (s.blast ? blast(s) : scene(s));
  for (const [kind, text] of page.log) if (/ERROR|exception/i.test(`${kind} ${text}`)) console.log(kind, text.slice(0, 300));
} finally {
  page.close();
  server.stop(true);
}

async function look([x, z], y, { far, side, up = 1.6 }) {
  const ex = x + Math.sin(side) * far, ez = z + Math.cos(side) * far, ey = await floor(ex, ez), pitch = Math.atan2(y + 0.55 - ey - up, far);
  await gd(`player.place(Vector3(${ex}, ${ey + up - 1.6}, ${ez}), ${side})`);
  await gd(`player.set("pitch", ${pitch})`);
}
async function scene(s) {
  await gd('module("weapons").hold_aim(false)');
  // through the PSO-1 of the SVD, else without the own arms
  await gd(`player.camera.set_cull_mask_value(2, ${!!s.zoom})`);
  if (s.zoom) { await gd('module("weapons").select(2)'); await Bun.sleep(1500); }
  await gd(`${zombies}.clear()`);
  await gd(`module("environment").set_env({"hour":${s.hour}.0,"rate":0.0,"weather":"${s.weather ?? 'clear'}"}, true, false)`);
  const y = await floor(...s.at);
  await look(s.at, y, s);
  if (s.hour > 20) await gd('module("weapons").light_torch()');
  await Bun.sleep(700);
  const b = await burrow(s.at, { ...s, yaw: 0 + Math.PI, lead: 2.6 }), files = [];
  for (const t of s.times) {
    while ((await now()) < b.at + t) await Bun.sleep(4);
    if (s.zoom && !files.length) { await gd('module("weapons").hold_aim(true)'); await Bun.sleep(900); }
    const file = join(o.out, `_${files.length}.png`);
    await page.shot(file);
    files.push(file);
  }
  const state = await gd(`${zombies}.burrows.stats()`);
  await Bun.$`magick montage ${files} -crop 860x620+210+80 +repage -resize 640x -tile ${Math.ceil(files.length / 2)}x -geometry +2+2 -quality 84 ${join(o.out, `${s.name}.webp`)}`;
  if (s.zoom) await gd('module("weapons").hold_aim(false)');
  console.log(s.name, state);
}
async function blast(s) {
  await gd('player.camera.set_cull_mask_value(2, false)');
  await gd(`${zombies}.clear()`);
  await gd('module("destruction").restore()');
  await gd(`module("environment").set_env({"hour":${s.hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
  const y = await floor(...s.at), id = next++, p = [s.at[0], y, s.at[1]], row = { id, p, r: 0.7, g: s.ground, st: 'open', at: (await now()) - 30 }, files = [];
  await look(s.at, y + { 5: 2.2, 15: 5, 40: 7 }[s.far], s);
  // (the light of a lamp in the hand: else the night shows only the fire)
  await gd(`module("weapons")._torch || ${s.hour > 20} == false || [module("weapons").light_torch(), true][1]`);
  await emit({ t: 'burrow', b: [row] });
  await Bun.sleep(1800);
  const shoot = async () => { const file = join(o.out, `_${files.length}.png`); await page.shot(file); files.push(file); };
  await shoot();
  const grenade = (d) => emit({ t: 'gblast', id: 9000 + next++, by: 77, k: 0, p: [p[0], y - 1.2, p[2]], deep: id }).then(() => emit({ t: 'burrow', b: [{ ...row, d, ...(d > 1 ? { st: 'closed', x: 1 } : {}) }] }));
  if (s.blast === 'two') { await grenade(1); await Bun.sleep(3000); }
  const from = await now();
  if (s.blast === 'c4') { await emit({ t: 'blast', id: 8000 + id, p, hole: 0, crater: 2, deep: id }); await emit({ t: 'burrow', b: [{ ...row, st: 'closed', x: 2 }] }); }
  else await grenade(s.blast === 'two' ? 2 : 1);
  for (const t of s.times) { while ((await now()) < from + t) await Bun.sleep(4); await shoot(); }
  await Bun.$`magick montage ${files} -resize 640x -tile ${Math.ceil(files.length / 2)}x -geometry +2+2 -quality 84 ${join(o.out, `${s.name}.webp`)}`;
  console.log(s.name, await gd(`${zombies}.burrows.stats()`));
}
/** The first break of a visit: no frame may wait for a program. Then 48 zombies before the eye, without and with 6 open holes, by turns. */
async function cost() {
  await look(GRASS, await floor(...GRASS), { far: 5, side: 0.3 });
  await Bun.sleep(3000);
  const calm = await page.frames(300), first = await burrow(GRASS, { kind: 'walker', ground: 0, yaw: Math.PI, lead: 2.2 });
  let worst = [];
  while ((await now()) < first.at + 4) { const f = await page.frames(100); worst = worst.concat(f.slice(-2)); }
  console.log('first break: the longest frames', worst.sort((a, b) => b - a).slice(0, 5).map((v) => v.toFixed(1)).join(' '), 'ms; before it', calm.slice(-3).map((v) => v.toFixed(1)).join(' '), 'ms');
  const at = [44, 20], y = await floor(...at), mean = (l) => l.reduce((a, b) => a + b, 0) / l.length;
  await gd(`module("environment").set_env({"hour":12.0,"rate":0.0,"weather":"clear"}, true, false)`);
  await look(at, y, { far: 14, side: 0.3 });
  await Bun.sleep(2000);
  const rows = { without: [], holes: [], climbs: [] };
  for (let i = 0; i < +o.pairs; i++) for (const how of i % 2 ? ['climbs', 'holes', 'without'] : ['without', 'holes', 'climbs']) {
    await gd(`${zombies}.clear()`);
    const z = [];
    for (let k = 0; k < 48; k++) z.push({ id: 500 + k, k: 0, v: k * 5, p: [at[0] - 7 + 2 * (k % 8), y, at[1] - 4 + 1.5 * Math.floor(k / 8)], yaw: 0, hp: 100, max: 100, lost: 0, how: 4, own: 0 });
    await emit({ t: 'zspawn', z });
    const t = await now();
    if (how !== 'without') await emit({ t: 'burrow', b: Array.from({ length: 6 }, (_, k) => ({ id: 900 + k, p: [at[0] - 7.5 + 3 * k, y, at[1] + 5], r: 0.7, g: 0, st: 'open', at: t - (how === 'holes' ? 60 : 0) })) });
    if (how === 'climbs') await emit({ t: 'zspawn', z: Array.from({ length: 8 }, (_, k) => ({ id: 600 + k, k: 0, v: k * 31, p: [at[0] - 7.5 + 3 * (k % 6), y, at[1] + 5], yaw: 3.14, hp: 100, max: 100, lost: 0, how: 1, own: 0, b: 900 + k % 6, up: t + 0.2 })) });
    await Bun.sleep(how === 'climbs' ? 300 : 1500);
    rows[how].push(mean(await page.frames(400)));
  }
  for (const [k, l] of Object.entries(rows)) { l.sort((a, b) => a - b); console.log(k.padEnd(8), 'median', l[l.length >> 1].toFixed(2), 'ms; all', l.map((v) => v.toFixed(2)).join(' ')); }
  await page.shot(join(o.out, 'cost.png'));
  console.log('destruction', await gd(`module("destruction").stats`));
}
