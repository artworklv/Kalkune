#!/usr/bin/env bun
// Which programs of the graphics card does no scene of the game draw? The loading does not wait for them (`rare` in web/src/shaders.js). The list is data/rare.json:
// tools/programs.mjs puts it into programs.bin. A program of the list is no fault: the game makes it when something needs it, and that frame is long.
//   rare.mjs --profile <dir of agent_queue.py> [--tiles build/town] [--part 0, 1, 2, 3 or 4]      needs a graphics card and a build with programs.bin; each part 5 to 7 min
// The first part writes a new list, the others only take programs out of it. A new shader is not in the list, so the loading waits for it.
// Only programs for the depth and for the shadows can be in the list. One that gives colours stops the game for 0.2 to 1.4 s at its first draw call, and the player sees it.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { unpack } from '../web/src/shaderStore.js';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), LIST = join(ROOT, 'data/rare.json'), WORLD = 'SceneDataBlock';
/** What a program is for: the values, constants and functions of its material, and the switches of the engine. The text itself changes with each work on a shader. */
const OWN = /^(?:const |uniform |flat |smooth |highp |mediump |lowp |out |in )*[a-z]\w* m_(\w+)/gm;
export const nameOf = ([vertex, fragment]) => `${[...new Set([...`${vertex}\n${fragment}`.matchAll(OWN)].map((m) => m[1]))].sort().join(' ')} | ${[vertex, fragment].map((t) => t.split('\n', 80).filter((l) => /^#define \w+ *$/.test(l)).map((l) => l.slice(8).trim()).join(' ')).join(' | ')}`;
/** The [vertex, fragment, feedback] texts, each program of the list with a fourth value 1. */
export function mark(programs, list = JSON.parse(readFileSync(LIST, 'utf8'))) {
  const rare = new Set(list);
  return programs.map((p) => (!p[2] && `${p[0]}${p[1]}`.includes(WORLD) && rare.has(nameOf(p)) ? [p[0], p[1], null, 1] : p.slice(0, 3)));
}
if (import.meta.main) await main();

async function main() {
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, tiles: { type: 'string' }, part: { type: 'string', default: '0' } } });
const { sectors } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')), of = (id) => sectors.find((s) => s.id === id);
// the programs that draw after the loading: below the queue of the page, so only what the card gets
const SEEN = `window.DRAWN = null; { const P = WebGL2RenderingContext.prototype; let now = null; const use = P.useProgram; P.useProgram = function (p) { now = p; use.call(this, p); };
  for (const k of ['drawArrays', 'drawElements', 'drawRangeElements', 'drawArraysInstanced', 'drawElementsInstanced']) { const f = P[k]; P[k] = function (...a) { if (DRAWN && now && !DRAWN.has(now)) DRAWN.set(now, this.getAttachedShaders(now).map((s) => this.getShaderSource(s))); return f.apply(this, a); }; } }`;
const web = join(ROOT, 'build/web'), server = serve(web, { tiles: o.tiles }), known = await unpack(new Blob([readFileSync(join(web, 'programs.bin'))]).stream());
const page = await open(`http://127.0.0.1:${server.port}/?debug&server=ws://127.0.0.1:9${o.tiles ? `&tiles=http://127.0.0.1:${server.port}/town` : ''}`, { profile: o.profile, before: SEEN, size: [640, 400] });
const ask = async (c) => JSON.parse(await page.eval(`(kalkune.debug(${JSON.stringify(JSON.stringify(c))}), kalkune.answer)`)), gd = (code) => ask({ run: code }), nap = Bun.sleep;
const emit = (ev) => gd(`module("net").event.emit(${JSON.stringify(ev).replace(/"z":(\d+)(?=[,}])/, '"z":$1.0')})`);
const env = (hour, weather = 'clear') => gd(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"${weather}"}, true, false)`);
const floor = async (x, z) => +(await gd(`ray(Vector3(${x}, 40, ${z}), Vector3(${x}, -60, ${z})).position.y`)).value || 0;
const turn = async ([x, y, z], n = 12, ms = 250) => { for (let i = 0; i < n; i++) { await ask({ place: [x, y + 0.1, z, i * 2 * Math.PI / n, 0] }); await nap(ms); } };
const drawn = new Set();
async function say(name) {
  const had = drawn.size;
  for (const texts of JSON.parse(await page.eval('JSON.stringify([...DRAWN.values()])'))) drawn.add(nameOf(texts));
  console.log(`${name}: ${drawn.size - had} more, ${drawn.size} in all`);
}
const TURRETS = { rules: { fill_s: 3, repair_s: 6, turn_s: 1, take_s: 2, height: 1.3, spare: 2, same: 2 }, kinds: [[40, 500, 14, 160, 240], [150, 400, 45, 160, 140], [20, 350, 90, 90, 60]].map(([box, health, range, arc, turn]) => ({ box, health, range, arc, turn, every: 1, least: 0.8 })) };
const COST = { repair: 0.5, wreck: 0.4, kinds: [1200, 2400, 3200].map((price) => ({ price, round: 1 })) };
async function defend([x, y, z]) {
  const SACKS = [24, 18, 12, 30], walls = [], people = [];
  for (let i = 0; i < 8; i++) {
    const a = i * Math.PI / 4, k = i % 4;
    walls.push([i + 1, k, x + 4 * Math.sin(a), y, z + 4 * Math.cos(a), a, SACKS[k] * (i === 7 ? 5 : 10), i === 7 ? 15 : SACKS[k], 2, 16]);
  }
  for (let i = 0; i < 4; i++) { const a = i * Math.PI / 2 + 0.4; people.push({ id: 60000 + i, name: 'Ilze', look: [0, 6, 2, 7][i], w: [11, 1, 8, 9][i], p: [x + 2.6 * Math.sin(a), y, z + 2.6 * Math.cos(a)], yaw: a, hp: 160, max: 160, st: 'shoot', sec: 'home', role: [0, 1, 1, 2][i], pose: [[2, 0, 1, 3][i], i], battles: 4, saves: 0 }); }
  await ask({ run: `module("works").demo(${JSON.stringify(walls)})` });
  await emit({ t: 'folk', list: people });
  // whole ones of each kind, one that is built, and a wreck, whose smoke needs the particles
  const states = ['scan', 'scan', 'scan', 'wreck', 'building'], rows = states.map((st, i) => { const a = i * Math.PI * 0.4 + 0.2; return { id: 59000 + i, k: i % 3, own: 'Anna', me: true, name: 'A', p: [x + 3.2 * Math.sin(a), y, z + 3.2 * Math.cos(a)], yaw: a, aim: a, hp: st === 'wreck' ? 0 : 200, n: 40, box: 0, heat: 0, mode: 'zombies', st, kills: 0 }; });
  await ask({ run: `module("turrets").take(${JSON.stringify({ t: 'welcome', turrets: rows, turretkinds: TURRETS, prices: { turrets: COST } })})` });
}
async function burn([x, y, z]) {
  const near = `module("plants").trees.near(${x}, ${z - 12}, 40.0)`, trees = [];
  for (let i = 0; i < Math.min(2, +(await gd(`${near}.size()`)).value); i++) trees.push(+(await gd(`${near}[${i}].id`)).value);
  const fires = Array.from({ length: 12 }, (_, i) => [8000 + i, x - 4 + (i % 6) * 1.5, y, z - 5 - 2 * Math.floor(i / 6), 300]);
  let wall = [x + 3, y + 1, z - 6, Math.PI / 2];      // the nearest wall takes the place of the wooden house
  for (let i = 0; i < 16; i++) {
    const a = i * Math.PI / 8, hit = String((await gd(`ray(Vector3(${x}, ${y + 1.5}, ${z}), Vector3(${x + 60 * Math.sin(a)}, ${y + 1.5}, ${z - 60 * Math.cos(a)}))`)).value);
    const [at, n] = ['position', 'normal'].map((k) => hit.match(new RegExp(`"${k}": \\(([^)]*)\\)`))?.[1].split(',').map(Number));
    if (at && Math.abs(n[1]) < 0.2) { wall = [...at, Math.atan2(n[2], n[0])]; break; }
  }
  await ask({ run: `module("fire").take(${JSON.stringify({ t: 'burn', p: fires, r: trees.map((id) => [id, 18]), z: [[50000, 300, -1], [50001, 300, -1]], w: [[8100, ...wall, 300, 0]] })})` });
  await ask({ run: `module("fire").valve(true, false)` });
  await ask({ run: `module("fire").aim(Vector3(${x}, ${y + 1.4}, ${z - 1}), Vector3(-0.2, 0, -1).normalized(), 0.0)` });
}
let id = 52000;
/** The dead of all kinds, some without arms, a blast and a grenade, then deaths. */
async function fight([x, y, z]) {
  const first = id;
  await emit({ t: 'zspawn', z: Array.from({ length: 10 }, (_, k) => ({ id: id++, k, v: 23 * k, p: [x - 5 + k, y, z - 6], yaw: Math.PI, hp: 100, max: 100, lost: k % 7, how: k % 3, own: 99 })) });
  await nap(1500);
  await emit({ t: 'blast', id: 8000 + id, p: [x + 4, y, z - 9], hole: 0, crater: 2 });
  await emit({ t: 'gblast', id: 8100 + id, by: 77, k: 0, p: [x + 3, y + 0.1, z - 7] });
  for (let i = 0; i < 6; i++) {
    await gd(`module("fx").muzzle(Vector3(${x}, ${y + 1.5}, ${z - 0.6}), Vector3(0, 0, -1), ${[1, 2, 8][i % 3]}, true)`);
    await gd(`module("fx").blood(Vector3(${x}, ${y + 1.2}, ${z - 4}), Vector3(0, 0, -1))`);
    await gd(`module("fx").impact(Vector3(${x + 1}, ${y}, ${z - 5}), Vector3(0, 1, 0), "earth", 0, Vector3(0, 0, -1))`);
    await emit({ t: 'zdie', z: first + i, by: 99, w: 1, part: i, p: [0, 1, -3], gib: i === 3 });
    await nap(350);
  }
}
const PARTS = [
  async () => {      // the strongpoints, by day with all that stands and burns there, and by night
    for (const p of [[-36, await floor(-36, -44), -44], ...['home', 'manor', 'jubilejas', 'tower', 'darza'].map((n) => of(n).sp.p), of('tower').breach[0].p]) {
      await env(13);
      await ask({ place: [p[0], p[1] + 0.1, p[2], 0, 0] });
      await nap(4000);
      await defend(p);
      await fight(p);
      await burn(p);
      await turn(p);
      await env(23, p === of('manor').sp.p ? 'rain' : 'clear');
      await nap(2500);
      await turn(p);
      await say(`${p.map(Math.round)}`);
    }
  },
  async () => {      // the guns, the vehicles, the weathers, the keys and the menus
    const yard = [-36, await floor(-36, -44), -44], many = +(await gd('module("vehicles").list.size()')).value;
    await env(13);
    await ask({ place: [yard[0], yard[1] + 0.1, yard[2], 0, 0] });
    const guns = +(await gd('module("weapons").ammo.size()')).value;
    await emit({ t: 'inv', hp: 100, armor: 0, ammo: Array(guns).fill(20) });
    for (let w = 0; w < guns; w++) {
      await gd(`module("weapons").carried.append(${w})`);      // else `select` does nothing
      await gd(`module("weapons").select(${w})`);
      await nap(700);
      await gd('module("weapons").set("_aim_held", true)');
      await nap(700);
      await gd('module("weapons")._try_fire()');
      await gd('module("weapons").set("_aim_held", false)');
      await nap(300);
    }
    if (+(await gd('module("weapons").current')).value !== guns - 1) throw new Error('the guns do not come into the hand');
    await say('guns');
    for (let c = 0; c < many; c++) {
      const [x, y, z] = String((await gd(`module("vehicles").list[${c}].position`)).value).match(/-?[\d.]+/g).map(Number);
      await ask({ place: [x + 4, y + 1, z, Math.PI / 2, 0] });
      await nap(500);
      await gd(`module("vehicles").seats.sit(${c}, 0)`);
      await nap(1500);
      await gd('module("vehicles").seats.leave()');
    }
    await say('vehicles');
    for (const [k, w] of ['cloudy', 'overcast', 'drizzle', 'rain', 'fog', 'sleet', 'clear'].entries()) for (const h of [6, 18]) {
      await env(h, w);
      await nap(1200);
      await turn(yard, 6);
      await ask({ place: [[-10, 60, 60], [0, 40, 120], [90, 30, 0], [-120, 30, 30]][k % 4].concat(k, -0.4) });
      await nap(1200);
    }
    await say('weathers');
    for (let i = 0; i < 4; i++) { await emit({ t: 'blast', id: 9000 + i, p: [yard[0] + 3 * i, yard[1] + 1, yard[2] - 6], hole: 1.5, crater: 2 }); await nap(1000); await turn(yard, 4); }
    await gd('module("weapons").binoculars.raise()');
    await nap(1200);
    await gd('module("weapons").binoculars.lower()');
    for (const name of ['settings', 'wars', 'guide', 'credits']) { await gd(`module("menu").open_over_game("${name}")`); await nap(1500); await page.key('Escape', true); await page.key('Escape', false); await nap(500); }
    for (const k of ['KeyM', 'KeyM', 'KeyI', 'KeyI', 'KeyY', 'KeyY', 'KeyB', 'KeyB', 'KeyN', 'KeyN', 'KeyL', 'KeyL', 'KeyT', 'Tab']) { await page.key(k, true); await page.key(k, false); await nap(900); }
    await say('holes, menus and keys');
  },
  () => walk(23), () => walk(13), () => drive()];
/** A drive through the streets that come from the tiles, by day and by night: only there are houses of the town with rooms and signs. */
async function drive() {
  const way = ['lake_road', 'tirgonu', 'transporta', 'sidings', 'manor', 'home', 'brick_end', 'mill'].map((id) => of(id).sp.p), speed = 40;
  for (const hour of [13, 23]) {
    await env(hour);
    await page.town({ do: 'view', x: way[0][0], z: way[0][2], yaw: -1.57 });
    await nap(6000);
    for (let i = 1; i < way.length; i++) {
      const [[x, , z], [to_x, y, to_z]] = [way[i - 1], way[i]];
      await page.town({ do: 'drive', x, z, to_x, to_z, speed });
      await nap(Math.hypot(to_x - x, to_z - z) / speed * 1000 + 500);
      await page.town({ do: 'view', x: to_x, z: to_z, yaw: 0 });
      await nap(2500);
      await turn([to_x, await floor(to_x, to_z), to_z], 6);
    }
    await say(`a drive at ${hour}`);
  }
}
/** A walk through the yard and round each strongpoint, with the torch and shots. */
async function walk(hour) {
  const spots = [];
  for (let x = -90; x <= 60; x += 22) for (let z = -90; z <= 60; z += 22) spots.push([x, z]);
  for (const { sp } of sectors) if (sp?.p) for (const [a, b] of [[0, 0], [14, 0], [-14, 0], [0, 14], [0, -14]]) spots.push([sp.p[0] + a, sp.p[2] + b]);
  spots.push([8, -44], [8, -30]);      // near a wall of house 16: at night a lamp gives the ground a shadow
  await gd('module("weapons").light_torch()');
  let last = [1e4, 0];
  await env(hour);
  await nap(2500);
  for (const [x, z] of spots) {
    const at = [x, await floor(x, z), z], far = Math.hypot(x - last[0], z - last[1]) > 60;
    last = [x, z];
    await ask({ place: [x, at[1] + 0.1, z, 0, 0] });
    await nap(far ? 2500 : 150);
    await gd(`module("fx").muzzle(Vector3(${x}, ${at[1] + 1.5}, ${z}), Vector3(0, 0, -1), 1, true)`);
    await turn(at, 4, 150);
  }
  await say(`a walk at ${hour}`);
}
try {
  await page.until(() => page.log.some(([, text]) => /site: ready/.test(text)), 240000);
  await nap(3000);
  await page.eval('(DRAWN = new Map(), 0)');
  await gd('module("weapons").set("always_active", true)');
  await PARTS[+o.part]();
  const world = known.filter((p) => !p[2] && `${p[0]}${p[1]}`.includes(WORLD)).map(nameOf), old = o.part === '0' ? world : JSON.parse(readFileSync(LIST, 'utf8'));
  const list = [...new Set(old)].filter((name) => !drawn.has(name) && !/ BASE_PASS\b/.test(name)).sort();
  writeFileSync(LIST, `${JSON.stringify(list, null, 1)}\n`);
  console.log(`${LIST}: ${list.length} names, ${world.filter((n) => list.includes(n)).length} of the ${known.length} programs`);
} finally {
  await page.quit();
  server.stop(true);
}
}
