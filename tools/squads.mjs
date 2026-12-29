#!/usr/bin/env bun
// The squads of the strongpoints in the web build (#95). `--server` = the directory of the server repository: its data/works.json has the posts.
//   squads.mjs --server <dir> --profile <dir of agent_queue.py>             pictures of the poses at the strongpoint of Home: LOOK at them
//   squads.mjs … --frames [--rounds 7]       the time of a frame with 0, 4 and 8 people, and of 48 zombies without and with 24 people
//   squads.mjs … --dead                    pictures of the dead at a wall (#130): climb, leap, blows, the charge
//   squads.mjs … --fall                    pictures of a wall that falls apart, slowly (#128)
//   squads.mjs … --rest                    a gun on a wall and the way over it, with real keys (#129)
//   squads.mjs … --shots [--binary <k16-server>]      rounds and a car at a wall of Home on a private server (#127)
//   squads.mjs … --play [--binary <k16-server>] [--sector manor]     an assault on a private server with real keys: orders, rounds, a second client that hears the same
import { spawn } from 'node:child_process';
import { mkdirSync, openSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, binary: { type: 'string' }, profile: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/squads') },
  frames: { type: 'boolean' }, play: { type: 'boolean' }, dead: { type: 'boolean' }, shots: { type: 'boolean' }, rest: { type: 'boolean' }, fall: { type: 'boolean' }, rounds: { type: 'string', default: '7' }, sector: { type: 'string', default: 'manor' }, size: { type: 'string', default: '0.1' }, only: { type: 'string', default: '' } } });
if (!o.server) { console.error('squads.mjs --server <directory of kalkune-16-server> --profile <dir>'); process.exit(1); }
const works = JSON.parse(readFileSync(join(o.server, 'data/works.json'), 'utf8')).sectors;
const strong = JSON.parse(readFileSync(join(ROOT, 'game/folk/strongpoints.json'), 'utf8')).sectors;
mkdirSync(o.out, { recursive: true });
const PORT = 5196, WS = 'ws://127.0.0.1:8796/ws', SACKS = [24, 18, 12, 30], LOOKS = [0, 6, 2, 7], GUNS = [11, 1, 8, 9], NAMES = ['Jānis', 'Marta', 'Igors', 'Ilze'];
const middle = (list) => list.toSorted((a, b) => a - b)[list.length >> 1];
let bad = 0, page;
const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const json = async (code) => JSON.parse(await ask(code));
const emit = (ev) => ask(`module("net").event.emit(${JSON.stringify(ev)})`);
const shot = (name) => page.shot(join(o.out, `${name}.png`));
/** A place in the frame of the strongpoint: x to the right, z to the back, from the crate. */
const spot = (at, x, z) => { const { crate: c, posts } = works[at], a = posts[0][3]; return [c[0] + x * Math.cos(a) + z * Math.sin(a), c[1], c[2] - x * Math.sin(a) + z * Math.cos(a)]; };
/** The eye itself at `from`, without a body: it looks at `to`. */
async function fly(from, to) {
  const dx = to[0] - from[0], dz = to[2] - from[2];
  await ask('player.set("flies", true)');
  await ask(`player.place(Vector3(${from[0]}, ${from[1] - 1.6}, ${from[2]}), ${Math.atan2(-dx, -dz)})`);
  await ask(`player.set("pitch", ${Math.atan2(to[1] - from[1], Math.hypot(dx, dz))})`);
  const y = Number(await ask('player.camera.global_position.y'));      // the height of the eye of who flies
  await ask(`player.place(Vector3(${from[0]}, ${from[1] - 1.6 + from[1] - y}, ${from[2]}), ${Math.atan2(-dx, -dz)})`);
}
/** The eye stands at `from` and looks at `to`. */
async function eye(from, to, up = 0) {
  await ask('player.set("flies", false)');
  const dx = to[0] - from[0], dz = to[2] - from[2], y = Number(await ask(`module("territory").ground(${from[0]}, ${from[2]})`)) || from[1];
  await ask(`player.place(Vector3(${from[0]}, ${y + 0.05 + up}, ${from[2]}), ${Math.atan2(-dx, -dz)})`);
  await ask(`player.set("pitch", ${Math.atan2(to[1] - y - up - 1.6, Math.hypot(dx, dz))})`);
}
const person = (at, k, more = {}) => {
  const q = (more.inner ? works[at].inner : works[at].posts)[k];
  return { id: 60000 + k, name: NAMES[k], look: LOOKS[k], w: GUNS[k], p: q.slice(0, 3), yaw: q[3], hp: 160, max: 160, st: 'shoot', sec: at, role: [0, 1, 1, 2][k], pose: [0, k], battles: [16, 4, 0, 9][k], saves: [1, 0, 0, 2][k], ...more };
};
async function start(query) {
  const server = serve(o.root, { port: PORT });
  page = await open(`http://127.0.0.1:${PORT}/?debug&${query}`, { profile: o.profile, size: [1600, 900] });
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await Bun.sleep(3000);
  return server;
}
const walls = (at, share) => ask(`module("works").demo(${JSON.stringify(works[at].pieces.map(([k, x, y, z, yaw], i) => [i + 1, k, x, y, z, yaw, Math.round(share * SACKS[k] * 10), SACKS[k], 2, 16]))})`);

async function pictures() {
  const at = 'home', wants = (name) => !o.only || o.only.split(',').includes(name);
  await ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  await ask('module("weapons").hands.set("shown", false)');
  await walls(at, 1);
  await eye(spot(at, 0, -1), spot(at, 0, -8));
  await Bun.sleep(6000);
  await emit({ t: 'folk', list: [0, 1, 2, 3].map((k) => person(at, k)) });
  await Bun.sleep(5000);
  const poses = (list) => emit({ t: 'fpose', l: list.map((p, k) => [60000 + k, p, k]) });
  /** From the side of post k, `far` m away, `back` m behind it. */
  const side = async (k, name, far = 1.7, back = 0.25, high = 1.15) => {
    const q = works[at].posts[k], a = q[3], left = k === 2 ? 1 : -1, from = [q[0] + left * far * Math.cos(a) + back * Math.sin(a), q[1] + high, q[2] - left * far * Math.sin(a) + back * Math.cos(a)];
    await fly(from, [q[0], q[1] + 0.85, q[2]]);
    await Bun.sleep(500);
    if (name) await shot(name);
  };
  const alone = async (...ks) => { for (let k = 0; k < 4; k++) await emit({ t: 'fgone', f: 60000 + k, why: 'left' }); await emit({ t: 'folk', list: ks.map((k) => person(at, k)) }); await Bun.sleep(1200); };
  if (wants('cycle')) for (const [k, who] of [[2, 'man'], [1, 'woman']]) {
    await alone(k);
    await poses([1, 1, 1, 1]);
    await side(k);
    await Bun.sleep(1500);
    await shot(`${who}-1-hidden`);
    await ask(`module("folk").all[${60000 + k}].actor.reload(false)`);
    await Bun.sleep(700);
    await shot(`${who}-2-loads`);
    await Bun.sleep(1800);
    for (const [i, ms] of [120, 230, 340].entries()) {      // one moment of the way up each time
      await poses([1, 1, 1, 1]);
      await Bun.sleep(900);
      await emit({ t: 'fpose', l: [[60000 + k, 0, k]] });
      await Bun.sleep(ms);
      await shot(`${who}-${3 + i}-up`);
    }
    await Bun.sleep(700);
    await shot(`${who}-6-aims`);
    await emit({ t: 'fpose', l: [[60000 + k, 1, k]] });
    await Bun.sleep(170);
    await shot(`${who}-7-down`);
    await Bun.sleep(600);
    await shot(`${who}-8-hidden`);
  }
  if (wants('squad')) {
    await alone(0, 1, 2, 3);
    await poses([2, 1, 0, 1]);
    await eye(spot(at, -2.2, -4.6), spot(at, 0.6, -8.2), 0);
    await Bun.sleep(1500);
    await shot('squad-behind');
    await eye(spot(at, 1.5, -14), spot(at, 0, -8), 0);
    await Bun.sleep(1500);
    await shot('squad-front');
    await alone(0);
    await poses([2]);
    await Bun.sleep(1500);
    await side(0, 'gunner', 1.9, 0.6);
    console.log('the legs of the gun, in the frame of the gunner:', await ask('module("folk").all[60000].actor.global_transform.affine_inverse() * module("folk").all[60000].actor._gun_places.legs.node.global_transform * module("folk").all[60000].actor._gun_places.legs.node.get_aabb()'), 'yaw', await ask('module("folk").all[60000].actor.yaw'), 'sill', await ask('module("folk").all[60000]._rest'));
    await alone(0, 1, 2, 3);
  }
  if (wants('work')) {
    await walls(at, 0.4);
    const job = works[at].jobs[2], end = job.at(-1), q = works[at].posts[2];
    await emit({ t: 'folk', list: [person(at, 3, { p: works[at].crate, yaw: q[3] }), person(at, 2, { p: end, yaw: q[3] })] });
    await eye(spot(at, -1.5, -2.5), spot(at, 0.6, 0.3), 0);
    await Bun.sleep(2500);
    await shot('store');
    await fly(spot(at, 0.2, -1.4).map((c, i) => c + (i === 1 ? 1.3 : 0)), spot(at, 1.25 * strong[at].side, 0.7).map((c, i) => c + (i === 1 ? 0.3 : 0)));
    await Bun.sleep(500);
    await shot('cart');
    await eye(spot(at, -1.5, -2.5), spot(at, 0.6, 0.3), 0);
    await emit({ t: 'fpose', l: [[60003, 3, 3]] });
    await Bun.sleep(480);
    await shot('sack-takes');
    await Bun.sleep(900);
    await shot('sack-holds');
    for (let i = 1; i < 14; i++) { const p = spot(at, 0.15 * i, -0.1 * i); await emit({ t: 'fmove', f: [[60003, ...p, 0]] }); await Bun.sleep(100); if (i === 11) await shot('sack-carries'); }
    await emit({ t: 'fpose', l: [[60002, 3, 2]] });
    await side(2, 'sack-at-wall', 1.9, 0.5, 1.4);
    await emit({ t: 'fpose', l: [[60002, 4, 2]] });
    await Bun.sleep(750);
    await shot('sack-puts');
    await Bun.sleep(700);
    await shot('sack-pats');
    await emit({ t: 'fpose', l: [[60003, 0, 3]] });
    await eye(spot(at, -1.5, -2.5), spot(at, 1.4, -1.0), 0);
    await Bun.sleep(700);
    await shot('sack-falls');
  }
  if (wants('wounded')) {
    await walls(at, 1);
    const q = spot(at, -0.6, -4.6);
    await emit({ t: 'folk', list: [person(at, 1, { st: 'down', hp: 0, left: 27, p: q }), person(at, 3, { p: spot(at, 0.35, -4.6), yaw: works[at].posts[0][3] + Math.PI / 2, pose: [5, 3] }), person(at, 0, { pose: [2, 0] }), person(at, 2, { pose: [0, 2] })] });
    await eye(spot(at, -0.2, -1.6), spot(at, -0.1, -4.8), 0);
    await Bun.sleep(1800);
    await shot('wounded');
    await fly(spot(at, 0.9, -3.4).map((c, i) => c + (i === 1 ? 1.2 : 0)), spot(at, 0.1, -4.6).map((c, i) => c + (i === 1 ? 0.4 : 0)));
    await Bun.sleep(500);
    await shot('medic');
    await emit({ t: 'folk', list: [person(at, 1), person(at, 3)] });
  }
  if (wants('run')) {
    await emit({ t: 'folk', list: [person(at, 0, { p: spot(at, -2, -6) }), person(at, 1, { p: spot(at, -3, -7) })] });
    await eye(spot(at, -1, -1.2), spot(at, 0, -5.5), 0);
    for (let i = 0; i < 16; i++) { await emit({ t: 'fmove', f: [[60000, ...spot(at, -2 + 0.28 * i, -6), 0], [60001, ...spot(at, -3 + 0.28 * i, -7), 0]] }); await Bun.sleep(100); if (i === 9 || i === 12) await shot(`run-${i}`); }
  }
  if (wants('calm')) {
    await emit({ t: 'folk', list: [0, 1, 2, 3].map((k) => person(at, k, { st: 'stand' })) });
    for (let k = 0; k < 4; k++) await ask(`module("folk").all[${60000 + k}].set("_fight_at", 99.0)`);
    await eye(spot(at, 0.3, -4.9), spot(at, 0.2, -7.6), 0);
    await Bun.sleep(1500);
    await ask('module("folk").squads.set("process_mode", 0)');
    await emit({ t: 'bark', f: 60000, k: 'comes.1.0', a: { n: 0, s: '', w: '', p: '' }, radio: false });
    await Bun.sleep(600);
    await shot('calm');
  }
}

/** The dead at a line of 7 walls; the damage of the server is played here. */
async function dead() {
  const at = 'home', d = works[at].posts[0][3];
  await ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  await ask('module("weapons").hands.set("shown", false)');
  const line = async (hp) => {
    const rows = [];
    for (let i = -3; i <= 3; i++) { const p = spot(at, 2 * i, -10), y = Number(await ask(`module("territory").ground(${p[0]}, ${p[2]})`)); rows.push([i + 4, 0, p[0], y, p[2], d, hp, 24, 1, 0]); }
    await ask(`module("works").demo(${JSON.stringify(rows)})`);
    return rows;
  };
  const wall = await line(240);
  const eyeAt = (x, up, z) => { const p = spot(at, x, z); return [p[0], wall[3][3] + up, p[2]]; };
  await eye(spot(at, 0, -6.5), spot(at, 0, -10));
  await Bun.sleep(9000);
  const come = async (list) => { await ask('module("net").set("mode", "play")'); await ask('module("net").set("alive", true)'); await ask('module("net").set("my_id", 1)'); await ask('module("zombies").clear()'); for (const [i, [k, x, z, more = {}]] of list.entries()) { const p = spot(at, x, z); p[1] = wall[3][3]; await ask(`module("zombies").add(${JSON.stringify({ id: i + 1, k, v: i * 7 + 3, p, yaw: d + Math.PI, hp: 100, max: 100, lost: 0, how: 0, own: 1, ...more })})`); } };
  const at1 = async (id) => (await ask(`module("zombies").all[${id}].over != null`)) === 'true' ? Number(await ask(`module("zombies").all[${id}].over.t`)) : -1;
  const state = async () => (await json('module("zombies").stats()')).near;
  const until = async (id, t, most = 9000) => { const from = Date.now(); while (Date.now() - from < most) { if ((await at1(id)) >= t) return; await Bun.sleep(16); } console.log('zombie', id, 'never came to', t, JSON.stringify(await state())); };
  // the feet of the player stay behind the wall, the eye is beside it
  const watch = async (from, to) => { await fly(from, to); };
  for (const [name, k, times] of [['climb', 0, [0.25, 0.7, 1.05, 1.5, 2.0]], ['leap', 1, [0.15, 0.4, 0.6, 0.85]], ['tear', 2, [0.05, 0.5, 0.75]], ['belly', 3, [0.2, 0.6]]]) {
    if (o.only && !o.only.split(',').includes(name)) continue;
    await line(240);
    await watch(eyeAt(2.9, 1.5, -8.9), eyeAt(0, 0.8, -10));
    await come([[k, 0.1, -13]]);
    for (const [i, t] of times.entries()) { await until(1, t); await shot(`dead-${name}-${i + 1}`); }
    console.log(name, JSON.stringify(await state()));
  }
  if (!o.only || o.only.includes('pack')) {
    await line(240);
    await watch(eyeAt(0.4, 1.65, -6.2), eyeAt(0, 0.9, -10));
    await come([[0, -2.2, -13], [6, -1, -13.4], [2, 0.6, -13], [1, 2, -16], [0, 1.6, -13.2], [4, -3.4, -14], [3, 3.2, -12]]);
    for (let i = 0; i < 8; i++) { await Bun.sleep(700); await shot(`dead-pack-${i + 1}`); }
    console.log('pack', JSON.stringify(await state()));
  }
}

/** Rounds and a car at the wall of Home, with the damage of a private server. */
async function rounds() {
  const at = 'home', log = openSync(join(o.out, 'server.log'), 'w'), n = 1;
  const env = { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: '127.0.0.1:8796', K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_HORDE: '0' };
  const srv = spawn(o.binary ?? join(o.server, 'target/release/k16-server'), [], { env, cwd: o.server, stdio: ['ignore', log, log] });
  let server;
  try {
    await Bun.sleep(1200);
    server = await start(`join=Anna&server=${WS}`);
    await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 60000);
    await ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
    await ask('module("weapons").set("always_active", true)');
    const [, x, y, z, yaw] = works[at].pieces[n], out = [Math.sin(yaw), Math.cos(yaw)], ids = await json('module("works").pieces.keys()');
    let id = 0;
    for (const k of ids) { const p = await json(`[module("works").pieces[${k}].place.x, module("works").pieces[${k}].place.z]`); if (Math.hypot(p[0] - x, p[1] - z) < 0.3) id = k; }
    const hp = async () => Number(await ask(`module("works").pieces[${id}].health`));
    const c = works[at].crate, s = Math.sign(out[0] * (c[0] - x) + out[1] * (c[2] - z)) || 1;
    await eye([x + s * out[0] * 3.2, y, z + s * out[1] * 3.2], [x, y + 0.75, z]);
    await Bun.sleep(8000);
    await page.until(async () => (await hp()) >= 240, 90000).catch(() => {});      // the squad repairs it first
    const before = await hp();
    for (let i = 0; i < 6; i++) { await page.click(); await Bun.sleep(170); }
    await page.click();
    await Bun.sleep(60);
    await shot('shots-1-dust');
    await Bun.sleep(1500);
    console.log(`piece ${id}: ${before} -> ${await hp()} after 7 rounds of gun ${await ask('module("weapons").current')}, bullets went on: ${await ask('module("weapons").shots.flying.size()')}`);
    await ask('module("weapons").hands.set("shown", false)');
    await eye([x + s * out[0] * 1.3, y, z + s * out[1] * 1.3], [x, y + 0.75, z]);
    await Bun.sleep(700);
    await shot('shots-2-holes');
    // the car
    const near = [];
    for (let k = 0; k < Number(await ask('module("vehicles").list.size()')); k++) near.push([k, ...await json(`[module("vehicles").list[${k}].position.x, module("vehicles").list[${k}].position.y, module("vehicles").list[${k}].position.z]`)]);
    near.sort((a, b) => Math.hypot(a[1] - x, a[3] - z) - Math.hypot(b[1] - x, b[3] - z));
    const [k, cx, cy, cz] = near[0], v = `module("vehicles").list[${k}]`;
    console.log('car', k, cx, cy, cz);
    for (const [dx, dz] of [[0, 1.6], [0, -1.6], [1.6, 0], [-1.6, 0], [0, 2.4], [0, -2.4]]) {
      await eye([cx + dx, cy, cz + dz], [cx, cy + 0.9, cz]);
      await Bun.sleep(500);
      const hint = await ask('module("hud").hint_text');
      await page.key('KeyF', true); await Bun.sleep(100); await page.key('KeyF', false);
      await Bun.sleep(400);
      await page.key('Digit1', true); await Bun.sleep(80); await page.key('Digit1', false);
      await Bun.sleep(2000);
      if (await ask(`${v}.is_mine()`) === 'true') break;
      console.log('no seat from', dx, dz, hint);
    }
    console.log('mine:', await ask(`${v}.is_mine()`));
    for (const speed of [7, 11.5]) {
      const from = [x + s * out[0] * 8, z + s * out[1] * 8], dir = [-s * out[0], -s * out[1]], g = Number(await ask(`module("territory").ground(${from[0]}, ${from[1]})`));
      await ask(`${v}.body.set("global_transform", Transform3D(Basis(Vector3(0,1,0), ${Math.atan2(-dir[0], -dir[1])}), Vector3(${from[0]}, ${g + 0.35}, ${from[1]})))`);
      await ask(`${v}.body.set("linear_velocity", Vector3(0,0,0))`);
      await Bun.sleep(1500);
      const had = await hp();
      await ask(`${v}.body.set("linear_velocity", Vector3(${dir[0] * speed}, 0, ${dir[1] * speed}))`);
      await Bun.sleep(700);
      await shot(`shots-car-${speed}`);
      await Bun.sleep(1200);
      console.log(`car at ${speed} m/s: piece ${had} -> ${await hp()}, now at`, await ask(`${v}.position`), 'health of the car', await ask(`${v}.hp`).catch(() => '?'));
    }
    await Bun.sleep(1500);
    await shot('shots-3-end');
  } finally { srv.kill(); server?.stop(true); }
}

/** A wall of 3 pieces in each state, and how it comes there: a tenth of the speed. */
async function fall() {
  const at = 'home', d = works[at].posts[0][3];
  await ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  await ask('module("weapons").hands.set("shown", false)');
  const rows = [];
  for (let i = -1; i <= 1; i++) { const p = spot(at, 2 * i, -10), y = Number(await ask(`module("territory").ground(${p[0]}, ${p[2]})`)); rows.push([i + 2, 0, p[0], y, p[2], d, 240, 24, 1, 0]); }
  await ask(`module("works").demo(${JSON.stringify(rows)})`);
  const eyeAt = (x, up, z) => { const p = spot(at, x, z); return [p[0], rows[1][3] + up, p[2]]; };
  await fly(eyeAt(1.6, 1.6, -6.6), eyeAt(0, 0.5, -10));
  await Bun.sleep(9000);
  const blow = Math.round(Math.atan2(Math.cos(d), Math.sin(d)) / (2 * Math.PI) * 64) & 63;      // to the side of the eye
  const hurt = (hp) => ask(`module("works").take(${JSON.stringify({ t: 'bhp', l: hp.map((h, i) => [i + 1, h, 24, blow]) })})`);
  let n = 0;
  const series = async (name, hp, times) => {
    await ask('Engine.set_time_scale(0.1)');
    const from = Date.now();
    await hurt(hp);
    for (const t of times) { await Bun.sleep(Math.max(0, t * 10000 - (Date.now() - from))); await shot(`fall-${++n}-${name}-${t}`); }
    await ask('Engine.set_time_scale(1.0)');
    await Bun.sleep(2500);
    await shot(`fall-${++n}-${name}-after`);
  };
  await series('tears', [240, 200, 240], [0.4]);
  await series('half', [240, 110, 240], [0.2, 0.45, 0.8, 1.1]);
  await series('stump', [240, 50, 240], [0.4, 0.8]);
  await series('heap', [240, 0, 240], [0.4]);
  await series('burst', [0, 0, 240], [0.12, 0.35, 0.7, 1.1]);
  console.log('pipelines and stats', await ask('module("works").stats()'));
}

/** The player at a whole wall and at a loophole: he rests his gun, shoots, and climbs over. */
async function rest() {
  const at = 'home', d = works[at].posts[0][3];
  await ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  await ask('module("weapons").set("always_active", true)');
  const rows = [];
  for (const [i, k] of [[-1, 0], [0, 3], [1, 0]]) { const p = spot(at, 2 * i, -10), y = Number(await ask(`module("territory").ground(${p[0]}, ${p[2]})`)); rows.push([i + 2, k, p[0], y, p[2], d, SACKS[k] * 10, SACKS[k], 1, 0]); }
  await ask(`module("works").demo(${JSON.stringify(rows)})`);
  const press = async (code) => { await page.key(code, true); await Bun.sleep(80); await page.key(code, false); };
  const stands = async (x) => { await eye(spot(at, x, -9.3), spot(at, x, -16)); await ask('player.set("pitch", 0.0)'); await Bun.sleep(900); };
  const state = () => ask('[player.mounted, player.sill, player.window.get("rest", false), player.window.get("jump", false), player.position, player.camera.global_position.y]');
  await stands(-2);
  await Bun.sleep(8000);
  await ask('module("weapons").select(11)').catch(() => {});
  await Bun.sleep(1500);
  console.log('gun', await ask('module("weapons").current'), 'at the wall', await state());
  await shot('rest-1-hint');
  await press('KeyV');
  await Bun.sleep(1200);
  console.log('V', await state());
  await shot('rest-2-gun');
  await page.eval('1');
  await ask('Engine.set_time_scale(1.0)');
  for (let i = 0; i < 5; i++) { await page.click(); await Bun.sleep(120); }
  await shot('rest-3-shoots');
  await ask('module("works").take({"t": "bhp", "l": [[1, 110.0, 24, 16]]})');
  await Bun.sleep(700);
  console.log('the wall fell', await state());
  await shot('rest-4-wall-fell');
  await stands(0);
  await press('KeyV');
  await Bun.sleep(1200);
  console.log('loophole', await state());
  await shot('rest-5-loophole');
  await press('KeyV');
  await stands(2);
  const from = await state();
  await ask('Engine.set_time_scale(0.2)');
  await press('Space');
  for (const [i, ms] of [900, 1000, 1000].entries()) { await Bun.sleep(ms); await shot(`rest-${6 + i}-over`); }
  await ask('Engine.set_time_scale(1.0)');
  await Bun.sleep(1200);
  console.log('Space', from, '->', await state());
  await shot('rest-9-behind');
}

/** 24 people at 6 walls, 48 zombies before them. */
async function frames() {
  const at = 'home', q = works[at].posts[0];
  await ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  const pieces = [], people = [];
  for (let s = 0; s < 6; s++) {
    const [ox, oz] = [(s % 3 - 1) * 9, Math.floor(s / 3) * -9];
    for (const [k, x, y, z, yaw] of works[at].pieces) { const d = spot(at, ox, oz), c = works[at].crate; pieces.push([pieces.length + 1, k, x + d[0] - c[0], y, z + d[2] - c[2], yaw, SACKS[k] * 10, SACKS[k], 2, 16]); }
    for (let k = 0; k < 4; k++) { const d = spot(at, ox, oz), c = works[at].crate, p = works[at].posts[k]; people.push({ ...person(at, k), id: 60000 + 4 * s + k, p: [p[0] + d[0] - c[0], p[1], p[2] + d[2] - c[2]], pose: [[2, 1, 0, 1][(k + s) % 4], k] }); }
  }
  await ask(`module("works").demo(${JSON.stringify(pieces)})`);
  await eye(spot(at, 0, 7), spot(at, 0, -14), 1.5);
  await Bun.sleep(16000);
  const folk = async (n) => { for (const p of people) await emit({ t: 'fgone', f: p.id, why: 'left' }); if (n) await emit({ t: 'folk', list: people.slice(0, n) }); };
  const zombies = async (n) => {
    for (let i = 0; i < 48; i++) await emit({ t: 'zgone', z: [i + 1] });
    for (let i = 0; i < n; i++) { const p = spot(at, (i % 12 - 5.5) * 2, -22 - 2.5 * Math.floor(i / 12)); await ask(`module("zombies").add(${JSON.stringify({ id: i + 1, k: i % 5 === 1 ? 1 : 0, v: i * 7, p, yaw: q[3] + Math.PI, hp: 100, max: 100, lost: 0, how: 0, own: 99 })})`); }
  };
  await zombies(48); await folk(24); await Bun.sleep(8000);
  console.log('bodies', await ask('module("folk").all.values().filter(func(n): return n.actor != null).size()').catch(() => '?'), 'stats', (await ask('module("zombies").stats()')).slice(0, 120));
  const PLANS = { nothing: [0, 0], '4 people': [4, 0], '8 people': [8, 0], '48 zombies': [0, 48], '48 zombies and 24 people': [24, 48] }, times = {}, load = {};
  for (let r = 0; r < +o.rounds; r++) for (const [title, [n, z]] of Object.entries(PLANS)) {
    await folk(n); await zombies(z);
    await Bun.sleep(3500);
    // the people move as in a fight
    const busy = setInterval(() => { if (n) emit({ t: 'fpose', l: people.slice(0, n).map((p, i) => [p.id, [0, 1][(Math.floor(Date.now() / 1500) + i) % 2], i % 4]) }).catch(() => {}); }, 1500);
    const t = await page.frames(240);
    clearInterval(busy);
    (times[title] ??= []).push([t[120], t[228]]);
    (load[title] ??= []).push([Number(await ask('RenderingServer.get_rendering_info(2)')), Number(await ask('RenderingServer.get_rendering_info(1)'))]);
    if (!r) await shot(`frames-${title.replaceAll(' ', '-')}`);
  }
  for (const [title, t] of Object.entries(times)) console.log(title.padEnd(26), 'median', middle(t.map((x) => x[0])).toFixed(2), 'p95', middle(t.map((x) => x[1])).toFixed(2), 'ms | draw calls', middle(load[title].map((x) => x[0])), 'triangles', middle(load[title].map((x) => x[1])), '| rounds', t.map((x) => x[0].toFixed(1)).join(' '));
  const diff = (a, b) => middle(times[a].map((x, i) => x[0] - times[b][i][0])).toFixed(2);
  console.log('4 people:', diff('4 people', 'nothing'), 'ms, 8 people:', diff('8 people', 'nothing'), 'ms, 24 people beside 48 zombies:', diff('48 zombies and 24 people', '48 zombies'), 'ms');
  const script = (code) => page.eval(`(() => { const run = (c) => { const from = performance.now(); for (let i = 0; i < 300; i++) k16(c); return performance.now() - from; }; run('1'); const none = run('1'); return (run(${JSON.stringify(code)}) - none) / 300; })()`);
  console.log('script of module folk, 24 people:', (await script('module("folk")._process(0.008)')).toFixed(3), 'ms;', 'squads alone:', (await script('module("folk").squads.step(0.008)')).toFixed(3), 'ms');
  await emit({ t: 'fwatch', sec: at, on: true });
  console.log('with the task to look:', (await script('module("folk").squads.step(0.008)')).toFixed(3), 'ms');
}

/** An assault on a private server; the keys are real, the look of the player is set. */
async function play() {
  const at = o.sector, log = openSync(join(o.out, 'server.log'), 'w');
  const env = { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: '127.0.0.1:8796', K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_ASSAULT: `${at}:${o.size}` };
  const srv = spawn(o.binary ?? join(o.server, 'target/release/k16-server'), [], { env, cwd: o.server, stdio: ['ignore', log, log] });
  let server, bot;
  const puts = [], gains = [], heard = { poses: {}, folk: {}, walls: {}, orders: [], says: 0 }, notes = [];
  try {
    await Bun.sleep(1200);
    server = await start(`join=Anna&server=${WS}`);
    await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 60000);
    const { join: hello } = await import(resolve(o.server, 'tools/join.mjs'));
    await eye(spot(at, 0.4, 0.9), spot(at, 0, -8));
    // the second client stands beside the player and hears all
    bot = new WebSocket(WS, { headers: { Origin: `http://127.0.0.1:${PORT}` } });
    bot.onopen = () => bot.send(hello('Bruno'));
    bot.onmessage = ({ data }) => {
      if (typeof data !== 'string') return;
      const e = JSON.parse(data);
      for (const w of e.works ?? (e.t === 'bnew' ? e.b : [])) heard.walls[w[0]] = { k: w[1], p: w.slice(2, 5), hp: w[6], sacks: w[7] };
      if (e.t === 'bhp') for (const [b, hp, n] of e.l) if (heard.walls[b]) { if (hp < heard.walls[b].hp) { heard.blows = (heard.blows ?? 0) + 1; heard.harm = (heard.harm ?? 0) + heard.walls[b].hp - hp; } Object.assign(heard.walls[b], { hp, sacks: n }); }
      if (e.t === 'bgone') for (const [b] of e.l) delete heard.walls[b];
      if (e.t === 'welcome') for (const f of e.folk) heard.folk[f.id] = f;
      if (e.t === 'folk') for (const f of e.list) { heard.folk[f.id] = f; if (f.pose) heard.poses[f.id] = f.pose; }
      if (e.t === 'fpose') for (const [f, p, k] of e.l) { heard.poses[f] = [p, k]; if (p === 4) puts.push(Date.now()); }
      if (e.t === 'bhp' && puts.length && e.l.some(([, hp]) => hp > 0)) { const ms = Date.now() - puts[0]; if (ms > 700) { gains.push(ms); puts.shift(); } }
      if (e.t === 'fgone') { delete heard.folk[e.f]; delete heard.poses[e.f]; }
      if (e.t === 'forder') { heard.orders.push(e); notes.push(`order ${e.k} by ${e.by}`); }
      if (e.t === 'fshot') heard.shots = (heard.shots ?? 0) + 1;
      if (e.t === 'bark') heard.says++;
      if (e.t === 'assault_end') notes.push(`end: ${JSON.stringify(e)}`);
      if (e.t === 'purse') notes.push(`purse of Bruno ${e.why ?? ''}`);
    };
    const beat = setInterval(() => {
      if (bot.readyState !== 1) return;
      const f = new DataView(new ArrayBuffer(18)), p = spot(at, 2.0, 1.5);
      f.setUint8(0, 1); p.forEach((c, k) => f.setInt32(1 + 4 * k, Math.round(c * 100), true)); f.setInt16(13, Math.random() * 100, true); f.setUint8(17, 255);
      bot.send(f.buffer);
    }, 200);
    const squad = async () => JSON.parse(await ask('module("folk").stats()')).squads[at] ?? [];
    const press = async (code, ms = 80) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); };
    const look = async (x, y, z) => { const p = spot(at, x, z), a = await json('[player.position.x, player.position.y, player.position.z]'); await ask(`player.set("yaw", ${Math.atan2(-(p[0] - a[0]), -(p[2] - a[2]))})`); await ask(`player.set("pitch", ${Math.atan2(p[1] + y - a[1] - 1.6, Math.hypot(p[0] - a[0], p[2] - a[2]))})`); await Bun.sleep(350); };
    const hint = () => ask('module("folk").squads.orders.now');
    await ask('module("weapons").set("always_active", true)');      // no pointer lock without a window
    await page.until(async () => (await squad()).length > 0, 60000);
    await Bun.sleep(4000);
    console.log('squad', JSON.stringify(await squad()));
    await shot('play-01-first');
    let n = 1;
    const snap = async (name) => shot(`play-${String(++n).padStart(2, '0')}-${name}`);
    // the crate: the use key
    await look(1.15 * (strong[at].side), 0.3, 0.1);
    console.log('at the crate:', await ask('module("hud").hint_text'), 'money', await ask('module("weapons").money'), 'rounds', await ask('module("folk").squads.rounds'));
    await snap('crate');
    await press('KeyF');
    await Bun.sleep(400);
    console.log('after the use key: money', await ask('module("weapons").money'), 'rounds', await ask('module("folk").squads.rounds'));
    // a wall of his own: Y, the third piece, a click, the use key
    const mine = () => ask('module("works").pieces.size()').then(Number);
    const before = await mine();
    for (const [x, z] of [[4, 5], [-4, 5], [0, 9], [7, 2], [-7, 2]]) {
      await eye(spot(at, x, z), spot(at, x * 1.3, z + 3));
      await ask('player.set("pitch", -0.55)');
      await press('KeyY');
      await Bun.sleep(300);
      if (x === 4) await snap('wheel');
      await press('Digit3');
      await Bun.sleep(700);
      const why = await ask('module("works").builder.why');
      await snap('outline');
      if (why) { console.log('no wall at', x, z, 'because', why); await press('KeyY'); continue; }
      await page.click();
      await Bun.sleep(800);
      const site = await mine(), from = Date.now();
      await page.key('KeyF', true);
      await Bun.sleep(1500);
      await snap('building');
      await Bun.sleep(3500);
      await page.key('KeyF', false);
      console.log('build mode', await ask('module("works").builder.mode'), `a wall at ${x}, ${z}: pieces ${before} -> ${site}, the use key for ${Date.now() - from} ms, stats`, await ask('module("works").stats()'), 'money', await ask('module("weapons").money'));
      await press('KeyY');
      await snap('built');
      if (site > before) break;
    }
    await eye(spot(at, 0.4, 0.9), spot(at, 0, -8));
    // the orders, each with its hint before the key
    const order = async (name, ...where) => {
      await look(...where);
      const before = await hint(), had = heard.orders.length, t = Date.now();
      await press('KeyU');
      let ms = -1;
      for (; Date.now() - t < 1500; await Bun.sleep(20)) if (heard.orders.length > had) { ms = Date.now() - t; break; }
      console.log(`order ${name}: hint ${before}, the others heard ${ms < 0 ? 'nothing' : `${heard.orders.at(-1).k} after ${ms} ms`}`);
      return before;
    };
    await order('back', 0, 0.1, 8);
    await snap('order-back');
    await Bun.sleep(5200);
    console.log('after "back"', JSON.stringify((await squad()).map((p) => p.slice(1, 6))));
    await snap('second-row');
    // the nearest front piece of the wall: this order is for who looks at it
    const { crate: c, pieces: all0 } = works[at], turn = works[at].posts[0][3];
    const front = all0.map(([, x, y, z]) => [(x - c[0]) * Math.cos(turn) - (z - c[2]) * Math.sin(turn), y - c[1] + 0.5, (x - c[0]) * Math.sin(turn) + (z - c[2]) * Math.cos(turn)]).filter((p) => p[2] < -5.6 && p[2] > -10).sort((a, b) => Math.abs(a[0]) - Math.abs(b[0]))[0];
    await order('front', ...front);
    await Bun.sleep(5200);
    console.log('after "front"', JSON.stringify((await squad()).map((p) => p.slice(1, 6))));
    await order('watch', 14, 3, -20);
    await snap('order-watch');
    await look(0, 1.2, -16);
    // the fight
    let same = 0, all = 0, shots = 0, ordered = 0;
    const began = Date.now(), seen = new Set(), over = new Set(), beats = new Set();
    for (let i = 0; Date.now() - began < 200000; i++) {
      await Bun.sleep(900);
      const list = await squad(), z = JSON.parse(await ask('module("zombies").stats()'));
      for (const [id, , , pose, post] of list) { all++; const p = heard.poses[id]; if (p && p[0] === pose && p[1] === post) same++; }
      for (const q of z.near) { if (q[2] === 8) over.add(q[0]); if (q[2] === 4) beats.add(q[0]); }
      const near = z.near.filter((q) => q[2] !== 5 && q[2] !== 6)[0];
      const poses = list.map((p) => p[3]).join('');
      if (near && Date.now() - ordered > 6500) {
        const a = await json('[player.position.x, player.position.y, player.position.z]'), p = near[3], h = 1.0;
        await ask(`player.set("yaw", ${Math.atan2(-(p[0] - a[0]), -(p[2] - a[2]))})`); await ask(`player.set("pitch", ${Math.atan2(p[1] + h - a[1] - 1.6, Math.hypot(p[0] - a[0], p[2] - a[2]))})`);
        await Bun.sleep(130);
        for (let k = 0; k < 4; k++) { await page.click(); await Bun.sleep(110); }
        if (/"shoot"/.test(await hint())) { ordered = Date.now(); const h0 = await hint(); await press('KeyU'); if (shots < 3) { await Bun.sleep(150); await snap('order-shoot'); shots++; console.log('order shoot: hint', h0); } }
      }
      for (const [want, name] of [['1', 'hidden'], ['2', 'gun-rests'], ['3', 'carries'], ['5', 'lifts']]) if (poses.includes(want) && !seen.has(want) && i > 1) { seen.add(want); await look(0, 0.9, -8); await snap(name); }
      if (list.some((p) => p[5] === 'down') && !seen.has('down')) { seen.add('down'); await snap('down'); }
      if (i % 12 === 0) { console.log(((Date.now() - began) / 1000).toFixed(0).padStart(4), 's zombies', z.zombies, 'squad', JSON.stringify(list.map((p) => [p[1], p[3], p[4], p[5]])), 'shots', heard.shots ?? 0, 'lines', heard.says, 'player', await ask('module("weapons").hp')); await snap(`fight-${i}`); }
      if (notes.some((t) => t.startsWith('end')) || (await ask('module("net").mode')) !== 'play') break;
    }
    clearInterval(beat);
    console.log(`the page and the other client agree on pose and post: ${same} of ${all}`);
    const hps = Object.entries(heard.walls).map(([b, w]) => [b, w.hp]).filter(([, hp]) => hp > 0);
    console.log(`the dead at the walls: ${over.size} in the air, ${beats.size} beat; the server took ${heard.harm ?? 0} health in ${heard.blows ?? 0} news, pieces that stand: ${hps.length}`);
    console.log([...new Set(notes)].join('\n'));
    if (gains.length) console.log(`a sack: the health of the wall rises ${Math.min(...gains)} to ${Math.max(...gains)} ms after the pose, the hands put it down after 1100 ms`);
    await Bun.sleep(2500);
    await snap('end');
    console.log('at the end', JSON.stringify(await squad()));
    // the player repairs what the dead broke
    const torn = Object.entries(heard.walls).filter(([, w]) => w.hp > 0 && w.hp < w.sacks * 10).sort(([, a], [, b]) => a.hp / a.sacks - b.hp / b.sacks)[0];
    if (torn && (await ask('module("weapons").alive')) === 'true') {
      const [, w] = torn, had = w.hp, c = spot(at, 0, 4), far = Math.hypot(c[0] - w.p[0], c[2] - w.p[2]);
      await eye([w.p[0] + 1.1 * (c[0] - w.p[0]) / far, w.p[1], w.p[2] + 1.1 * (c[2] - w.p[2]) / far], [w.p[0], w.p[1] + 0.3, w.p[2]]);
      await Bun.sleep(500);
      console.log('at the torn wall:', await ask('module("hud").hint_text'), had, 'of', w.sacks * 10);
      await page.key('KeyF', true);
      await Bun.sleep(1200);
      await snap('repair');
      await Bun.sleep(2000);
      await page.key('KeyF', false);
      console.log(`repaired by the use key: ${had} -> ${w.hp} in 3.2 s`);
    } else console.log('no torn wall to repair, or the player is dead');
    // the link breaks
    srv.kill();
    await Bun.sleep(5000);
    console.log('without the server:', await ask('module("net").mode'), 'people', await ask('module("folk").all.size()'));
  } finally { bot?.close(); srv.kill(); server?.stop(true); }
}

let server;
try {
  if (o.play) await play();
  else if (o.shots) await rounds();
  else { server = await start('server=ws://127.0.0.1:9'); await (o.frames ? frames() : o.rest ? rest() : o.fall ? fall() : o.dead ? dead() : pictures()); }
  for (const [, text] of page.log.filter(([, t]) => /^(SCRIPT )?ERROR|shader:/i.test(t)).slice(0, 8)) { bad++; console.log(text.slice(0, 400)); }
  writeFileSync(join(o.out, 'log.txt'), page.log.map(([k, t]) => `${k} ${t}`).join('\n'));
} finally { page?.close(); server?.stop(true); }
if (bad) { console.log(`FAILED: ${bad}`); process.exit(1); }
