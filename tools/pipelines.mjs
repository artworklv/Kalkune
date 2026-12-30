#!/usr/bin/env bun
// Counts the render pipelines of a frame at the places with the most of them (web/src/pipelines.js says why there is a limit): the war with all
// its things in one view and walls, and a slow turn round the place. It counts what the page draws, so any computer can do it.
//   pipelines.mjs --profile <dir of agent_queue.py> [--tiles <dir>] [--only home,manor …] [--list <file>] [--web <dir>] [--with none | walls,squad,turrets,wreck,fire: what stands round the player]
//     [--memory <minutes>: the assault goes on with the player among the squad, and the memory must stay flat]
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { LIMIT } from '../web/src/pipelines.js';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), STEP = 15, FRAMES = 4, AFTER = LIMIT + 4;      // a blast lasts only some seconds
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, tiles: { type: 'string' }, web: { type: 'string', default: join(ROOT, 'build/web') }, list: { type: 'string' }, only: { type: 'string', multiple: true, default: [] }, shot: { type: 'string' }, memory: { type: 'string', default: '0' }, with: { type: 'string', default: 'walls,squad' } } });
const { sectors } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')), of = (id) => sectors.find((s) => s.id === id);
// the places with the most things in the view (28 of December): the strongpoint, or a breach
const TURRETS = { rules: { fill_s: 3, repair_s: 6, turn_s: 1, take_s: 2, height: 1.3, spare: 2, same: 2 }, kinds: [[40, 500, 14, 160, 240], [150, 400, 45, 160, 140], [20, 350, 90, 90, 60]].map(([box, health, range, arc, turn]) => ({ box, health, range, arc, turn, every: 1, least: 0.8 })) };
const COST = { repair: 0.5, wreck: 0.4, kinds: [1200, 2400, 3200].map((price) => ({ price, round: 1 })) };
const PLACES = [['home', of('home').breach[0].p, 12], ['home', of('home').sp.p, 23], ['manor', of('manor').sp.p, 12], ['jubilejas', of('jubilejas').sp.p, 23], ['tower', of('tower').breach[0].p, 12], ['darza', of('darza').sp.p, 23]];
const server = serve(o.web, { tiles: o.tiles }), url = `http://127.0.0.1:${server.port}/?debug&pipelines&join=Count&look=0&server=ws://127.0.0.1:9${o.tiles ? `&tiles=http://127.0.0.1:${server.port}/town` : ''}`;
// each memory that a program of the page gives away or takes: that of the engine is the largest
const KEEP = `window.MEMORIES = []; for (const name of ['instantiate', 'instantiateStreaming']) { const was = WebAssembly[name].bind(WebAssembly); WebAssembly[name] = async (from, imports) => { const out = await was(from, imports);
  for (const list of [out.instance ?? out, ...Object.values(imports ?? {})].map((x) => Object.values(x.exports ?? x))) for (const m of list) if (m instanceof WebAssembly.Memory && !MEMORIES.includes(m)) MEMORIES.push(m); return out; }; }`;
const page = await open(url, { profile: o.profile, before: KEEP });
const ask = async (c = {}) => JSON.parse(await page.eval(`(kalkune.debug(${JSON.stringify(JSON.stringify(c))}), kalkune.answer)`));
const rows = [];
const emit = (ev) => {
  const text = JSON.stringify(ev, (key, v) => { if (typeof v === 'number' && !Number.isFinite(v)) throw new Error(`event ${ev.t}: ${key} is ${v}`); return v; }).replace(/"z":(\d+)(?=[,}])/, '"z":$1.0');      // the page knows the number of a zombie as the float of the wire
  return ask({ run: `module("net").event.emit(${text})` });
};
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
/** All that burns at one time: a stream, the ground, a body, the nearest tree, a wall. */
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
let grows = [];
const gd = (code) => ask({ run: code });
/** The most pipelines in 4 frames while `s` seconds go, and how many of them a Mac makes again in a frame: at once and in the worst part of a second. */
async function watch(row, s, act) {
  const end = Date.now() + 1000 * s, made = [];
  row.most = 0;
  for (let i = 0; Date.now() < end; i++) {
    if (act) await act(i);
    await page.eval('(kalkune.pipelines.start(), 0)');
    await page.frames(FRAMES);
    const part = JSON.parse(await page.eval('JSON.stringify(kalkune.pipelines.stop())'));
    if (part.count > row.most) Object.assign(row, { most: part.count, list: part.list });
    made.push(part.made);
  }
  row.made = made.reduce((a, b) => a + b, 0) / made.length;
  rows.push(row);
  console.log(`${row.name.padEnd(10)} ${row.hour} h, ${row.what}: at most ${row.most} pipelines in a view, ${row.made.toFixed(1)} made again in a frame, limit ${row.limit}`);
}
/** An assault at house 16, made of the events of a server: the dead climb out of 3 holes and stand before the walls of a squad. */
async function assault(hour) {
  const HOLES = [[-20.75, 18.25], [-23.75, 15.25], [-17.5, 16]], [x, z] = [-20.75, 29.25], net = 'module("net")', name = 'assault';
  const floor = async (a, b) => +(await gd(`ray(Vector3(${a}, 40, ${b}), Vector3(${a}, -60, ${b})).position.y`)).value, now = async () => +(await gd(`${net}.server_time()`)).value;
  // without a server the page has no clock of one: a hole and a climb have a time
  await page.eval(`k16(${JSON.stringify(`${net}.playout.arrive(1000.0, Engine.get_singleton("Time").get_ticks_usec() / 1000000.0)`)})`);
  const y = await floor(x, z), look = () => ask({ place: [x, y + 0.05, z, 0, 0.05] });
  await gd(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
  await gd('module("destruction").restore()');
  await gd('module("zombies").clear()');
  await look();
  await Bun.sleep(4000);
  await defend('home', [x, y, z]);
  const rowsOf = await Promise.all(HOLES.map(async ([a, b], i) => ({ id: 700 + 20 * hour + i, p: [a, await floor(a, b), b], r: i ? 0.7 : 1.4, g: 0, st: 'open', at: (await now()) - 30 })));
  await emit({ t: 'burrow', b: rowsOf });
  const dead = (i, p, more = {}) => ({ id: 50000 + i, k: i % 10, v: (i * 37) % 256, p, yaw: Math.PI, hp: 100, max: 100, lost: i % 5 === 3 ? 6 : 0, how: 0, own: 99, ...more });
  await emit({ t: 'zspawn', z: Array.from({ length: 14 }, (_, i) => dead(i, [x - 6 + (i % 7) * 2, y, z - 4 - 3 * Math.floor(i / 7)])) });
  let next = 100;
  const climb = async () => { const h = rowsOf[1 + next % 2]; await emit({ t: 'zspawn', z: [dead(next++, h.p, { k: next % 3, how: 1, b: h.id, up: await now() })] }); };
  if (hour > 20) await emit({ t: 'hflare', id: 900 + hour, by: 77, left: 60, held: false, p: [x + 2, y + 0.3, z - 5], v: [0, 0, 0] });
  await ask({ weapon: 4 });
  await gd('module("weapons").select(4)');
  await climb();
  await Bun.sleep(7000);
  await look();
  await climb();
  await watch({ name, hour, what: 'C4 in the hand', limit: LIMIT }, 5, async (i) => { if (i % 12 === 11) await climb(); });
  if (hour > 20) await emit({ t: 'hflare', id: 950 + hour, by: 77, left: 60, held: false, p: [x - 2, y + 0.3, z - 6], v: [0, 0, 0] });
  const eye = `Vector3(${x}, ${y + 1.5}, ${z - 0.6})`, fight = async (i) => {
    if (i % 12 === 5) await climb();
    await gd(`module("fx").muzzle(${eye}, Vector3(0, 0, -1), ${[0, 1, 8][i % 3]}, ${i % 2 === 0})`);
    await gd(`module("fx").muzzle(Vector3(${x + 2.5}, ${y + 1.4}, ${z}), Vector3(0, 0, -1), 11)`);
    await gd(`module("fx").blood(Vector3(${x - 1 + i % 3}, ${y + 1.2}, ${z - 4}), Vector3(0, 0, -1))`);
    await gd(`module("fx").impact(Vector3(${x + 1}, ${y}, ${z - 5}), Vector3(0, 1, 0), "earth", 0, Vector3(0, 0, -1))`);
  };
  await gd('module("weapons").select(1)');
  await Bun.sleep(1200);
  await watch({ name, hour, what: 'the fire of the guns', limit: LIMIT }, 5, fight);
  // the katana: its trail, and the parts of those that it cut
  const strokes = async (what, first) => {
    await emit({ t: 'purse', money: 100, own: 0xffff, gren: [1, 1, 1], flares: 1 });
    await gd('module("weapons").select(15)');
    await emit({ t: 'zspawn', z: [0, 1, 2, 3].map((i) => dead(first + i, [x - 3 + 2 * i, y, z - 3.5], { k: i % 2 })) });
    await Bun.sleep(1500);
    await watch({ name, hour, what, limit: LIMIT }, 6, async (i) => {
      if (i % 4 === 0) await gd('module("weapons").blade.press(true)');
      if (i % 4 === 2) await gd('module("weapons").blade.press(false)');
      if (i % 3 === 1 && i < 12) await emit({ t: 'zdie', z: 50000 + first + (i - 1) / 3, by: 99, w: 15, part: 0, p: [0, 0, 0], gib: false, b: { o: [x, y + 1.6, z], d: [0, -0.1, -1], a: 0.5 * i } });
      if (i % 12 === 5) await climb();
    });
    const [gun, lie, cut] = JSON.parse((await gd('[module("weapons").current, module("zombies").horde.corpses.size(), 16 - module("zombies").horde._cut_rows.size()]')).value);
    console.log(`           gun ${gun} in the hand, ${lie} bodies lie there, ${cut} of them are cut`);
    if (gun !== 15 || cut < 4) { console.error('The katana cut nobody: this count says nothing about it.'); process.exitCode = 1; }
  };
  await strokes('the katana', 4000 + 10 * hour);
  // the chainsaw: its smoke, the chain, the wedge in a tree; those that it cut lie there already
  let bites = 0;
  const saws = async (what, first) => {
    await gd('module("weapons").set("always_active", true)');      // no hand holds the mouse here, and an engine stops without it
    await gd('module("weapons").set("own", -1)');
    await gd('module("weapons").set_kit({"k": [16, 1, 0], "m": module("weapons").kit.m}, false)');
    await gd('module("weapons").select(16)');
    await emit({ t: 'zspawn', z: [0, 1].map((i) => dead(first + i, [x - 0.1 + 0.2 * i, y, z - 1.1 - 0.5 * i], { k: 2 * i })) });      // one behind the other before the bar
    for (const [i, act] of [[0, 'notch(ID, 8, 9, 60.0)'], [1, 'clean([ID.0, 0.0])']]) {      // an open notch in one tree, another one sawn through
      const id = (await gd(`module("plants").trees.near(${x}, ${z}, 60.0)[${i}].id`)).value;
      if (i) await emit({ t: 'trees', f: [+id, 58, 8, 9] });
      await gd(`module("plants").falls.${act.replace('ID', id)}`);
      if (i) await emit({ t: 'logs', f: [+id, 30, 150, 36] });      // and that one lies in parts
    }
    await Bun.sleep(1200);
    await gd('module("weapons").saw.press(true)');
    await Bun.sleep(100);
    await emit({ t: 'sawst', st: 1, fuel: 100, ok: true, s: 0.9 });
    await Bun.sleep(1200);
    await watch({ name, hour, what, limit: LIMIT }, 5, async (i) => {
      bites = Math.max(bites, +(await gd('module("weapons").saw.st')).value);
      if (i === 12) await emit({ t: 'zdie', z: 50000 + first, by: 99, w: 16, part: 0, p: [0, 0, 0], gib: false, b: { o: [x, y + 1.6, z], d: [0, -0.1, -1], a: 1.4 } });
      if (i % 12 === 5) await climb();
    });
    const wood = (await gd('[module("plants").falls._wedges.visible_instance_count, module("plants").falls._own.size(), module("plants").logs._ends.visible_instance_count]')).value;
    console.log(`           the engine came to the state ${bites} (3 = full revs, 4 = it cuts), notches, cut trees, ends of parts: ${wood}`);
    if (bites < 4) { console.error('The chainsaw cut nobody: this count says nothing about it.'); process.exitCode = 1; }
    await gd('module("weapons").saw.press(false)');
    await gd('module("weapons").saw.stop()');
    await gd('module("weapons").set("always_active", false)');
    bites = 0;
  };
  await saws('the chainsaw', 4100 + 10 * hour);
  await gd('module("weapons").select(4)');
  await Bun.sleep(1500);
  await emit({ t: 'blast', id: 8000 + hour, p: rowsOf[0].p, hole: 0, crater: 2, deep: rowsOf[0].id });
  await emit({ t: 'burrow', b: [{ ...rowsOf[0], st: 'closed', x: 2 }] });
  await emit({ t: 'gblast', id: 8100 + hour, by: 77, k: 0, p: [x + 3, y + 0.1, z - 7] });
  for (const z of [2, 3, 4]) await emit({ t: 'zdie', z: 50000 + z, by: 99, w: 4, part: 0, p: [0, 2, 1], gib: true });      // torn parts lie there
  await watch({ name, hour, what: 'the 5 s after a blast', limit: AFTER }, 5, async (i) => { if (i % 3 === 0) await fight(i); });
  if (o.shot) await page.shot(`${o.shot}-${hour}.png`);
  if (o.with.includes('fire')) {
    await gd('module("weapons").set("own", -1)');
    await gd('module("weapons").set_kit({"k": [14, 1, 0], "m": module("weapons").kit.m}, false)');
    await gd('module("weapons").select(14)');
    await emit({ t: 'zspawn', z: [0, 1].map((i) => dead(i, [x - 2 + 3 * i, y, z - 5])) });
    await burn([x, y, z]);
    await Bun.sleep(6000);
    await watch({ name, hour, what: 'a stream, burning ground, bodies, trees and a wall', limit: LIMIT }, 6, fight);
    console.log(`           it burns: ${(await gd('[module("fire").patches.size(), module("fire").zombies_.size(), module("fire").streams.size(), module("fire").wood.trees.size(), module("fire").wood.squares.size()]')).value} (patches, bodies, streams, trees, walls)`);
    if (o.shot) await page.shot(`${o.shot}-fire-${hour}.png`);
    await gd('module("fire").valve(false, false)');
    await strokes('the katana while all of it burns', 4500 + 10 * hour);
    if (o.shot) await page.shot(`${o.shot}-katana-${hour}.png`);
    await saws('the chainsaw while all of it burns', 4600 + 10 * hour);
    if (o.shot) await page.shot(`${o.shot}-saw-${hour}.png`);
    await gd('module("fire").clear()');
  }
  if (hour < 20 && +o.memory) await live({ x, y, z, holes: rowsOf, dead, fight, climb });
  await emit({ t: 'burrow', b: rowsOf.map((h) => ({ ...h, st: 'healed' })) });
  for (let i = 0; i < 4; i++) await emit({ t: 'fgone', f: 60000 + i, why: 'left' });
  await gd('module("zombies").clear()');
  await gd('module("weapons").select(1)');
}
/** The fight goes on for `--memory` minutes and the player walks among the squad, the heads at 0.3 to 1 m. What is made for each distance or each
 *  event fills the memory: it must stay flat after the first minute. */
async function live({ x, y, z, holes, dead, fight, climb }) {
  const used = async () => ({ wasm: Math.max(0, ...JSON.parse(await page.eval('JSON.stringify(MEMORIES.map((m) => m.buffer.byteLength))'))) / 2 ** 20,
    ...Object.fromEntries(await Promise.all([['resources', 8], ['nodes', 9], ['card', 14]].map(async ([k, n]) => [k, +(await gd(`Performance.get_monitor(${n})`)).value]))) });
  const minutes = +o.memory, start = Date.now(), seen = [];
  let hole = null;
  for (let i = 0; seen.length <= minutes; i++) {
    const t = (Date.now() - start) / 1000;
    if (t >= 60 * seen.length) {
      seen.push(await used());
      const { wasm, resources, nodes, card } = seen.at(-1);
      console.log(`memory after ${seen.length - 1} min: ${wasm.toFixed(0)} MB of the engine, ${(card / 2 ** 20).toFixed(0)} MB of the card, ${resources} resources, ${nodes} nodes`);
    }
    const a = (Math.floor(t / 5) % 4) * Math.PI / 2 + 0.4, far = 0.65 + 0.35 * Math.sin(t * 2.3), way = t * 1.7, px = x + 2.6 * Math.sin(a) + far * Math.sin(way), pz = z + 2.6 * Math.cos(a) + far * Math.cos(way);
    await ask({ place: [px, y + 0.05, pz, way + 0.4 * Math.sin(t * 3.1), 0.2 * Math.sin(t)] });
    if (i % 3 === 0) await fight(i);
    if (i % 40 === 20 && i < 320) await climb();
    if (i % 60 === 30) {
      const first = 1000 + i;
      await emit({ t: 'zspawn', z: [0, 1, 2].map((k) => dead(first + k, [x - 4 + 4 * k, y, z - 6])) });
      await Bun.sleep(300);
      for (const k of [0, 1, 2]) await emit({ t: 'zdie', z: 50000 + first + k, by: 99, w: 4, part: 0, p: [0, 2, 1], gib: true });
    }
    if (i % 120 === 60) {
      await emit({ t: 'blast', id: 9000 + i, p: hole.p, hole: 0, crater: 2, deep: hole.id });
      await emit({ t: 'burrow', b: [{ ...hole, st: 'closed', x: 2 }] });
    }
    if (i % 120 === 0) {
      if (hole) await emit({ t: 'burrow', b: [{ ...hole, st: 'healed' }] });
      hole = { ...holes[0], id: 2000 + i };
      await emit({ t: 'burrow', b: [hole] });
    }
    if (i % 120 === 0) await emit({ t: 'gblast', id: 9500 + i, by: 77, k: 0, p: [x + 3, y + 0.1, z - 7] });
    await Bun.sleep(60);
  }
  const from = seen[1], to = seen.at(-1);
  grows = ['wasm', 'resources', 'nodes', 'card'].filter((k) => to[k] > 1.05 * from[k]);
  if (grows.length) console.log(`The memory grows: ${grows.join(', ')}.`);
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
    const row = { name, hour, limit: LIMIT, most: 0, made: 0, all: new Map() };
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
  if (!o.only.length || o.only.includes('assault')) for (const hour of [12, 23]) await assault(hour);
  // in each kind of build a wrong number can also cost time in each frame, so the counts of such a run say nothing
  const broken = page.faults.filter((text) => /SCRIPT ERROR/.test(text));
  if (broken.length) console.log(`${broken.length} script errors, the first: ${broken[0].slice(0, 300)}`);
  else if (!+(await gd('Performance.get_monitor(4)')).value) console.log('No word about script errors: a release build is silent about most of them. `tools/build.sh --debug` tells them.');
  if (o.list) writeFileSync(o.list, JSON.stringify(rows.map(({ name, hour, what, list }) => ({ name, hour, what, list })), null, 1));
  if (rows.some((r) => r.most > r.limit)) console.log('Too many. docs/modules.md, "Rules of the shaders", says how to have fewer; --list writes them down.');
  process.exitCode = rows.length && rows.every((r) => r.most <= r.limit) && !grows.length && !broken.length ? 0 : 1;
} finally {
  page.close();
  server.stop(true);
}
