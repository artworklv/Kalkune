#!/usr/bin/env bun
// The turrets in the web build (#138 to #142). Without --play: pictures of the three kinds, their levels and states by day, night, in rain and in fog,
// on the meadow west of house 20: LOOK at them. It also counts what the bodies add to a frame.
//   turrets.mjs --profile <dir of agent_queue.py> [--out build/turrets] [--root <web build>] [--only day,night] [--frames]
//   turrets.mjs --brute …     a Brute breaks a turret, 12 pictures round the deadly blow
//   tools/turrets_play.mjs has the run with keys against a private server
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { MAC } from './card.mjs';
import { open, serve } from './page.mjs';
import { refused } from './picture.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string', default: join(ROOT, 'build/turrets') }, root: { type: 'string', default: join(ROOT, 'build/web') }, only: { type: 'string', default: '' }, frames: { type: 'boolean' }, brute: { type: 'boolean' }, rounds: { type: 'string', default: '7' } } });
const RULES = { owned: 3, world: 2, sector: 4, apart: 3, spare: 2, put_r: 4, hand_r: 2.5, build_s: 4, free_r: 0.7, safe_r: 25, zombie_r: 6, fill_s: 3, repair_s: 6, turn_s: 1, take_s: 2, height: 1.3 };
const KINDS = [
  { id: 'broom', for_sale: true, health: 500, box: 40, range: 14, least: 0, arc: 140, turn: 160, burst: 1, burst_s: 0, pellets: 8, first: false },
  { id: 'mg', for_sale: true, health: 400, box: 150, range: 45, least: 0, arc: 120, turn: 90, burst: 6, burst_s: 0.5, pellets: 1, first: false },
  { id: 'marksman', for_sale: true, health: 300, box: 40, range: 90, least: 10, arc: 70, turn: 40, burst: 1, burst_s: 0, pellets: 1, first: true }];
const COST = { repair: 0.5, wreck: 0.4, kinds: [{ item: 'tur_sg', price: 1200, round: 4 }, { item: 'tur_mg', price: 2400, round: 1 }, { item: 'tur_mk', price: 3200, round: 6 }] };
const SKIES = { day: [12, 'clear'], night: [22, 'clear'], rain: [14.5, 'rain'], fog: [9, 'fog'] };
const X = -88, Z = -32;
mkdirSync(o.out, { recursive: true });
const server = serve(o.root), page = await open('about:blank', { profile: o.profile, size: [1600, 900], before: o.frames ? '' : MAC });
const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const take = (ev) => ask(`module("turrets").take(${JSON.stringify(ev)})`);
const shot = (name) => page.shot(join(o.out, `${name}.png`));
const heights = new Map();
async function ground(x, z) {
  const key = `${x.toFixed(2)}, ${z.toFixed(2)}`;
  if (!heights.has(key)) heights.set(key, Number(await ask(`module("territory").ground(${key})`)));
  return heights.get(key);
}
const row = async (id, k, x, z, more = {}) => ({ id, k, own: 'Anna', me: true, name: '', p: [x, await ground(x, z), z], yaw: Math.PI, aim: Math.PI, hp: KINDS[k].health, n: KINDS[k].box, box: 0, heat: 0, mode: 'zombies', st: 'scan', kills: 0, ...more });
const hello = (rows) => take({ t: 'welcome', turrets: rows, turretkinds: { rules: RULES, kinds: KINDS }, prices: { turrets: COST } });
/** The eye stands at (x, z) and looks at the place `to`, `high` m over the ground there. */
async function eye(x, z, to, high = 0.9, up = 0) {
  const y = await ground(x, z), far = Math.hypot(to[0] - x, to[1] - z), there = await ground(...to);
  await ask(`player.place(Vector3(${x}, ${y + 0.05 + up}, ${z}), ${Math.atan2(-(to[0] - x), -(to[1] - z))})`);
  await ask(`player.set("pitch", ${Math.atan2(there + high - y - up - 1.62, far)})`);
}
async function calm() {
  await ask('module("weapons").hands.set("shown", false)');
  await ask('module("hud")._layer.set_visible(false)');
}
const sky = ([hour, weather]) => ask(`module("environment").set_env({"hour":${hour.toFixed(2)},"rate":0.0,"weather":"${weather}"}, true, false)`);
let bad = 0;

async function pictures() {
  await page.until(async () => /Node3D/.test(await ask('module("players")._shadow')), 20000);
  await ask('module("players").set("process_mode", 4)');
  await ask('module("players")._shadow.set("visible", false)');      // the sun is behind the eye
  const three = [await row(59000, 1, X - 1.7, Z), await row(59001, 0, X, Z), await row(59002, 2, X + 1.7, Z)];
  await hello(three);
  await page.until(async () => JSON.parse(await ask('module("turrets").stats()')).loaded, 60000);
  for (const [name, at] of Object.entries(SKIES)) {
    if (o.only && !o.only.split(',').includes(name)) continue;
    await sky(at);
    await hello(three);
    await eye(X - 1.2, Z - 3.6, [X, Z]);
    await Bun.sleep(5000);
    await calm();
    await shot(`${name}-three`);
    for (const [i, title] of ['mg', 'broom', 'mk'].entries()) {
      const x = X - 1.7 + 1.7 * i;
      await eye(x + 0.9, Z - 1.25, [x, Z], 1.05);
      await Bun.sleep(500);
      await shot(`${name}-${title}`);
    }
    if (name === 'day' || name === 'night') {
      await eye(X - 4.4, Z + 1.3, [X - 1.7, Z], 0.9);
      await Bun.sleep(500);
      await shot(`${name}-box`);
      for (const [far, title] of [[14, 'middle'], [30, 'far']]) { await eye(X, Z - far, [X, Z]); await Bun.sleep(700); await shot(`${name}-${title}`); }
      // the states
      const n = ['hot', 'empty', 'wreck'];
      await hello([]);
      await hello(three.map((r, i) => ({ ...r, st: n[i], hp: i === 2 ? 0 : r.hp })));
      await eye(X - 0.6, Z - 3.4, [X, Z]);
      await Bun.sleep(1500);
      await shot(`${name}-states`);
      await eye(X + 1.7 + 1.2, Z - 1.9, [X + 1.7, Z], 0.6);
      await Bun.sleep(400);
      await shot(`${name}-wreck`);
      await hello([]);
      await take({ t: 'turret', list: [{ ...three[1], st: 'building' }] });
      await eye(X + 1.0, Z - 2.2, [X, Z], 0.6);
      for (const ms of [300, 1100, 1100]) { await Bun.sleep(ms); await shot(`${name}-building-${ms === 300 ? 0 : heights.has('b') ? 2 : (heights.set('b', 1), 1)}`); }
      heights.delete('b');
      // the fire: the zombie is made by the page
      await hello(three);
      const y = await ground(X, Z - 12);
      await ask(`module("zombies").add(${JSON.stringify({ id: 7, k: 0, v: 3, p: [X - 1, y, Z - 12], yaw: 0, hp: 100, max: 100, lost: 0, how: 0, own: 99 })})`);
      await take({ t: 'turaim', g: 59000, z: 7 });
      await take({ t: 'turaim', g: 59002, z: 7 });
      await take({ t: 'turaim', g: 59001, z: 7 });
      await eye(X + 4.2, Z + 2.2, [X - 0.5, Z - 3], 1.2);
      await Bun.sleep(2500);
      await shot(`${name}-aims`);
      for (let i = 0; i < 4; i++) {
        await take({ t: 'turshot', g: 59000, z: 7, h: [1, 0, 1, 2, 0, 1] });
        await take({ t: 'turshot', g: 59001, z: 7, h: [1, 0, 1, 1, 0, 1, 0, 0] });
        await take({ t: 'turshot', g: 59002, z: 7, h: [1] });
        await shot(`${name}-fire-${i}`);
        await Bun.sleep(700);
      }
      await take({ t: 'turhit', g: 59001, z: 7 });
      await ask('module("net").event.emit({"t":"zgone","z":[7]})');
    }
  }
  const card = await page.eval('CARD.programs()');
  console.log(`programs: ${card.programs}, the most textures of one: ${card.most} of 16`);
  bad += card.over.length;
}

/** A Brute breaks a turret, six times slower: the arm, the mount and the fall must meet. The page moves the Brute, this tool answers as the server does. */
async function brute() {
  const LAG = 0.12, SLOW = 0.16;      // s of the game: the way to the server and back; the speed of the time
  await calm();
  for (const [name, side, front] of [['side', 4.3, -0.6], ['behind', 1.7, -4.4]]) {
    await sky(SKIES.day);
    await ask('module("net").set("my_id", 0)');
    await hello([await row(59000, 1, X, Z)]);
    await eye(X + side, Z + front, [X, Z + 0.4], 1.0);
    await page.until(async () => JSON.parse(await ask('module("turrets").stats()')).loaded, 60000);
    await Bun.sleep(4000);
    const y = await ground(X, Z + 5);
    await ask(`module("zombies").add(${JSON.stringify({ id: 9, k: 7, v: 3, p: [X, y, Z + 5], yaw: 0, hp: 800, max: 800, lost: 0, how: 0, own: 0, tgt: 59000 })})`);
    await page.until(async () => /[a-z]/.test(await ask('module("zombies").all[9].body')), 60000).catch(() => {});
    await ask('Engine.set("time_scale", 1.0)');
    let blows = 0, hurt = await ask('module("turrets").all[59000].hurt_at'), due = 0, files = [], notes = [], shots = 0;
    const from = Date.now(), look = () => ask('[module("turrets")._clock, module("turrets").all[59000].hurt_at, module("zombies").all[9].attack.get("t", -1.0), module("zombies").all[9].attack.get("hit", -1.0), module("zombies").all[9].position.distance_to(module("turrets").all[59000].place), module("turrets").all[59000].body._rock, module("turrets").all[59000].body._broken, float(str(module("zombies").all[9].attack.get("clip", "")) in ["Slam", "AttackR"])]').then((t) => JSON.parse(t.replaceAll('inf', 'null').replaceAll('-null', 'null')));
    let end = Infinity;
    while (Date.now() - from < 90000 && shots < 140) {
      const [clock, at, t, contact, far, rock, broken, arm] = await look(), strikes = arm > 0;
      await ask(`Engine.set("time_scale", ${strikes || blows >= 2 ? SLOW : 1})`);
      if (strikes && t < contact) hurt = '';
      else if (strikes && !hurt && rock > 0.5) {
        hurt = 'yes'; blows++; due = clock + LAG;
        console.log(`${name}: blow ${blows} at ${t.toFixed(2)} s of its clip (contact ${contact.toFixed(2)}), the Brute is ${far.toFixed(2)} m away`);
      }
      if (due && clock >= due) {
        due = 0;
        await take({ t: 'turhit', g: 59000, z: 9 });
        const hp = blows >= 2 ? 0 : 190;
        await take({ t: 'turs', l: [[59000, hp, hp ? 90 : 0, 0, 0, 0, hp ? 'scan' : 'wreck']] });
        if (!hp) { end = clock + 1.3; await ask('module("zombies").all[9].set("target", 0)'); }
      }
      if (strikes || clock < end && blows >= 2) {
        const f = join(o.out, `_brute-${String(shots++).padStart(2, '0')}.png`);
        await page.shot(f);
        files.push(f); notes.push([blows, t, contact, rock, broken]);
      }
      if (clock > end) break;
    }
    await ask('Engine.set("time_scale", 1.0)');
    // the pictures round the deadly blow: 12 of them
    const first = notes.findIndex(([n]) => n >= 2), near = [-4, -2, -1, 0, 1, 2, 3, 5, 7, 9, 12, 15].map((i) => files[first + i]).filter(Boolean);
    await Bun.$`magick montage ${near} -crop 900x700+350+120 +repage -resize 600x -tile 4x -geometry +3+3 -quality 84 ${join(o.out, `brute-${name}.webp`)}`;
    console.log(name, 'pictures', files.length, 'around the blow', JSON.stringify(notes.slice(Math.max(0, first - 5), first + 7).map((n) => n.map((v) => +Number(v).toFixed(2)))));
    if (blows < 2) { bad++; console.log('the Brute struck', blows, 'times'); }
    await Bun.$`rm -f ${files}`;
    await ask('module("net").event.emit({"t":"zgone","z":[9]})');
    await hello([]);
  }
}

/** The time of a frame with 0 and 4 turrets that fire, near the eye. */
async function frames() {
  const four = [];
  for (let i = 0; i < 4; i++) four.push(await row(59000 + i, i % 3, X - 4.5 + 3 * i, Z));
  await sky(SKIES.day);
  const times = { none: [], four: [] }, load = {};
  const y = await ground(X, Z - 14);
  await ask(`module("zombies").add(${JSON.stringify({ id: 7, k: 0, v: 3, p: [X, y, Z - 14], yaw: 0, hp: 100, max: 100, lost: 0, how: 0, own: 99 })})`);
  await eye(X, Z + 6, [X, Z]);
  await hello(four);
  await Bun.sleep(15000);
  for (let r = 0; r < +o.rounds; r++) for (const title of ['none', 'four']) {
    await hello(title === 'four' ? four : []);
    for (const t of title === 'four' ? four : []) await take({ t: 'turaim', g: t.id, z: 7 });
    await Bun.sleep(1500);
    const busy = title === 'four' ? setInterval(() => { for (const t of four) take({ t: 'turshot', g: t.id, z: 7, h: t.k === 1 ? [1, 0, 1, 0, 0, 1] : t.k ? [1] : [1, 0, 1, 0, 1, 0, 0, 0] }).catch(() => {}); }, 1000) : 0;
    const t = await page.frames(200);
    clearInterval(busy);
    times[title].push(t[100]);
    load[title] = [Number(await ask('RenderingServer.get_rendering_info(2)')), Number(await ask('RenderingServer.get_rendering_info(1)'))];
  }
  const middle = (l) => l.toSorted((a, b) => a - b)[l.length >> 1];
  console.log('frame, median ms: none', middle(times.none).toFixed(2), 'four that fire', middle(times.four).toFixed(2), 'difference in the same round', middle(times.four.map((v, i) => v - times.none[i])).toFixed(2));
  console.log('draw calls and triangles of all passes:', JSON.stringify(load));
  const script = (code) => page.eval(`(() => { const run = (c) => { const from = performance.now(); for (let i = 0; i < 400; i++) k16(c); return performance.now() - from; }; run('1'); const none = run('1'); return (run(${JSON.stringify(code)}) - none) / 400; })()`);
  await hello(four);
  await Bun.sleep(1000);
  console.log('script of the module, 4 turrets:', (await script('module("turrets")._process(0.004)')).toFixed(3), 'ms for a frame');
}
try {
  await page.send('Page.navigate', { url: `http://127.0.0.1:${server.port}/?debug&server=ws://127.0.0.1:9` });
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await (o.frames ? frames() : o.brute ? brute() : pictures());
  for (const [, text] of refused(page).slice(0, 5)) { bad++; console.log('REFUSED', text.slice(0, 300)); }
  for (const [, text] of page.log.filter(([, t]) => /^(SCRIPT )?ERROR|shader:/i.test(t)).slice(0, 8)) { bad++; console.log(text.slice(0, 400)); }
} finally { page.close(); server.stop(true); }
if (bad) { console.log(`FAILED: ${bad}`); process.exit(1); }
