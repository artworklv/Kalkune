#!/usr/bin/env bun
// The seats of the vehicles with two pages on a private server and real keys: LOOK at the pictures in build/seats.
//   seats.mjs --server <dir of the server repository> --binary <k16-server> --profile <dir of agent_queue.py> --ports      the firing ports of the BTR (#184)
//   … --brute     a Brute throws a car, turns the BTR over and breaks its gun; hands put it right (#233), --what car or btr, --do swing, lift or gun, --late a third page comes back in the middle of the deed
//   … --mounts    the dead on a car and on the BTR on two pages: up, before the sight, off by a drive (#224)
//   … --hull      the dead round the BTR, from each seat (#220)
//   … --pull      the dead pull the driver out of his car, twice: a friend helps, then he throws it off (#186); both pages compare the two bodies
import { spawn } from 'node:child_process';
import { mkdirSync, openSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, binary: { type: 'string' }, profile: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/seats') },
  ports: { type: 'boolean' }, pull: { type: 'boolean' }, hull: { type: 'boolean' }, mounts: { type: 'boolean' }, brute: { type: 'boolean' }, do: { type: 'string' }, late: { type: 'boolean' }, what: { type: 'string' }, car: { type: 'string', default: '1' }, only: { type: 'string', default: '1,3,4,5,6,7' } } });
const pages = [];
const PORT = 5207, WS = 'ws://127.0.0.1:8807/ws';
mkdirSync(o.out, { recursive: true });
let bad = 0;
const check = (ok, what) => { console.log(`${ok ? 'ok   ' : 'WRONG'} ${what}`); if (!ok) bad++; };

/** A page with its hands: `ask` runs a GDScript expression, `press` a real key, `shot` a picture. */
async function player(name, size) {
  const page = await open(`http://127.0.0.1:${PORT}/?debug&pipelines&join=${name}&server=${WS}`, { profile: join(o.profile, name), size });
  pages.push(page);
  const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
  const p = {
    page, ask, name,
    press: async (code, ms = 70) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); },
    mouse: (type, button = 'left') => page.send('Input.dispatchMouseEvent', { type, x: size[0] / 2, y: size[1] / 2, button, clickCount: 1 }),
    shot: (file) => page.shot(join(o.out, `${file}.png`)),
    /** The render pipelines of the frames of 0.4 s (tools/pipelines.mjs). */
    async count(what) {
      await page.eval('(kalkune.pipelines.start(), 0)');
      await Bun.sleep(400);
      console.log(`     ${name}, ${what}: ${JSON.parse(await page.eval('JSON.stringify(kalkune.pipelines.stop())')).count} pipelines`);
    },
    /** The feet at `at`, the eye to `to`. */
    async stand(at, to) {
      const [dx, dy, dz] = [to[0] - at[0], to[1] - at[1] - 1.6, to[2] - at[2]];
      await ask(`player.place(Vector3(${at}), ${Math.atan2(-dx, -dz)})`);
      await ask(`player.set("pitch", ${Math.atan2(dy, Math.hypot(dx, dz))})`);
    },
  };
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 90000);
  await page.click();
  return p;
}

async function ports() {
  const a = await player('Anna', [1280, 720]), b = await player('Boris', [960, 540]);
  let n = 0;
  while ((await a.ask(`module("vehicles").kind(${n})`)) !== '1') n++;
  const v = `module("vehicles").list[${n}]`;
  const world = async (x, y, z) => { const t = await a.ask(`${v}.transform * Vector3(${x}, ${y}, ${z})`); return t.replace(/[()]/g, '').split(',').map(Number); };
  for (const p of [a, b]) await p.ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  await a.stand(await world(3.0, 0.1, 0.5), await world(0, 1.4, 0.5));
  await b.stand(await world(6, 0.1, -4), await world(0, 1.4, -1));
  await Bun.sleep(5000);
  for (const p of [a, b]) await p.ask('module("weapons").set("always_active", true)');      // no mouse is in this browser
  await b.ask('module("weapons").hands.set("position", Vector3(0, -50, 0))');
  await a.press('KeyF');
  await Bun.sleep(400);
  let first = true;
  for (const seat of o.only.split(',').map(Number)) {
    if (first) await a.press(`Digit${seat + 1}`); else { await a.ask(`module("vehicles").seats.sit(${n}, ${seat})`); }
    first = false;
    await a.page.until(async () => (await a.ask('module("vehicles").seat_state().get("s", -1)')) === String(seat), 8000).catch(() => {});
    await Bun.sleep(1600);
    if (seat === 3) await a.shot('seat-3-inside');
    await a.count(`seat ${seat}`);
    await a.press('KeyQ');
    await Bun.sleep(700);
    check((await a.ask('module("vehicles").seat_state().get("port", false)')) === 'true', `seat ${seat}: Q puts the gun into the port`);
    await a.press('Digit1');
    await Bun.sleep(1200);
    // the other page stands 5 m before the port, beside the line of fire
    const mid = Number(await a.ask(`${v}.kind.ports[${seat}].middle`)), ball = (await a.ask(`${v}.kind.ports[${seat}].at`)).replace(/[()]/g, '').split(',').map(Number), way = mid - 0.45 * Math.sign(mid || 1);
    await b.stand(await world(ball[0] - 2.2 * Math.sin(way), 0.1, ball[2] - 2.2 * Math.cos(way)), await world(ball[0] + 0.7 * Math.cos(way), ball[1] - 0.35, ball[2] - 0.7 * Math.sin(way)));      // the port is beside his own gun
    await Bun.sleep(1500);
    await a.count(`seat ${seat}, the gun in the port`);
    await a.shot(`port-${seat}-own`);
    await b.shot(`port-${seat}-seen`);
    const me = `module("players").list[${await a.ask('module("net").my_id')}]`;
    const gun = (await b.ask(`${v}.transform.affine_inverse() * ${me}.actor.muzzle_world()`)).replace(/[()]/g, '').split(',').map(Number), out = Math.hypot(...gun.map((x, i) => x - ball[i]));
    check(out > 0.25 && out < 0.45, `seat ${seat}: the other page sees the muzzle ${out.toFixed(2)} m before the port`);
    const had = Number(await a.ask('module("weapons").ammo[module("weapons").current]'));
    await a.mouse('mousePressed');
    await Bun.sleep(180);
    const flash = (async () => { for (let i = 0; i < 5; i++) await b.shot(`port-${seat}-fires-${i}`); })();      // a flash is short
    await Bun.sleep(700);
    await a.shot(`port-${seat}-own-fires`);
    await flash;
    await a.mouse('mouseReleased');
    await Bun.sleep(700);
    const left = Number(await a.ask('module("weapons").ammo[module("weapons").current]'));
    const kept = await a.ask('module("weapons").ammo');
    check(left < had, `seat ${seat}: ${had - left} rounds, magazine ${left} (${kept})`);
    check(Number(await b.ask(`${v}.fumes`)) > 0, `seat ${seat}: the other page heard the shots: smoke in the hull ${await b.ask(`${v}.fumes`)}`);
    if (seat === 3) {
      await a.mouse('mousePressed', 'right');
      await Bun.sleep(900);
      await a.shot('port-3-sights');
      await a.mouse('mouseReleased', 'right');
      await a.press('KeyR');
      await Bun.sleep(1100);
      await a.shot('port-3-reload');
      await Bun.sleep(2500);
    }
    await a.press('KeyQ');
    await Bun.sleep(600);
    check((await a.ask('module("vehicles").seat_state().get("port", true)')) === 'false', `seat ${seat}: Q takes it out`);
  }
}

// the dead round the BTR with the player in it (#220): they come by themselves, and no body is in the hull from any seat
async function hull() {
  const a = await player('Anna', [1280, 720]);
  let n = 0;
  while ((await a.ask(`module("vehicles").kind(${n})`)) !== '1') n++;
  const v = `module("vehicles").list[${n}]`, vec = (t) => t.replace(/[()]/g, '').split(',').map(Number);
  await a.ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  const at = vec(await a.ask(`${v}.position`));
  await a.stand([at[0] + 3, at[1] + 0.3, at[2]], at);
  await Bun.sleep(4000);
  for (let i = 0; i < 6 && (await a.ask('module("vehicles").seat_state().get("s", -1)')) !== '3'; i++) { await a.ask(`module("vehicles").seats.sit(${n}, 3)`); await Bun.sleep(1200); }
  await a.ask('module("zombies").siege(true)');
  let near = 0, inside = 0, shots = 0;
  const end = Date.now() + 150000;
  const seats = [3, 0, 1, 2, 4, 6, 7];
  while (Date.now() < end && shots < seats.length + 2) {
    await Bun.sleep(400);
    const ids = (await a.ask('module("zombies").all.keys()')).replace(/[\[\]]/g, '').split(',').map((x) => x.trim()).filter(Boolean);
    near = 0;
    for (const id of ids) {
      const l = vec(await a.ask(`${v}.transform.affine_inverse() * module("zombies").all[${id}].draw`));
      if (Math.abs(l[0]) < 2.6 && Math.abs(l[2]) < 5) near++;
      if (Math.abs(l[0]) < 1.4 && Math.abs(l[2]) < 3.4 && l[1] < 1.8) { inside++; console.log(`     zombie ${id} in the hull at ${l}`); }
    }
    if (near < 5) continue;
    if (shots < seats.length) {
      await a.ask(`module("vehicles").seats.sit(${n}, ${seats[shots]})`);
      await Bun.sleep(1500);
      await a.shot(`hull-seat-${seats[shots]}`);
    } else {
      await a.press('KeyV');
      await Bun.sleep(700);
      await a.shot(`hull-outside-${shots - seats.length}`);
    }
    shots++;
  }
  check(shots >= seats.length, `${near} of the dead stood at the hull, ${shots} pictures`);
  check(inside === 0, `${inside} times one in the hull`);
  await a.page.key('KeyW', true); await Bun.sleep(2500); await a.shot('hull-drives'); await a.page.key('KeyW', false);
  const faults = a.page.log.filter(([, t]) => /SCRIPT ERROR/.test(t));
  check(faults.length === 0, `${faults.length} script errors ${faults[0] ?? ''}`);
}

// (#224) Anna drives, Boris looks from outside or sits at the gun
async function mounts() {
  const a = await player('Anna', [1280, 720]), b = await player('Boris', [1280, 720]);
  const vec = (t) => t.replace(/[()]/g, '').split(',').map(Number);
  for (const p of [a, b]) await p.ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  let btr = 0;
  while ((await a.ask(`module("vehicles").kind(${btr})`)) !== '1') btr++;
  const state = async (p, n, slots) => { const out = []; for (let s = 0; s < slots; s++) out.push(Number(await p.ask(`module("zombies").riders.on(${n}, ${s})`))); return out; };
  const seat = async (p, n, s) => { for (let i = 0; i < 6 && (await p.ask('module("vehicles").seat_state().get("s", -1)')) !== String(s); i++) { await p.ask(`module("vehicles").seats.sit(${n}, ${s})`); await Bun.sleep(1200); } };
  for (const [n, slots, other, title] of [[btr, 6, 2, 'btr'], [Number(o.car), 4, 4, 'car']].filter((r) => !o.what || o.what === r[3])) {
    const v = `module("vehicles").list[${n}]`, at = vec(await a.ask(`${v}.position`));
    for (const p of [a, b]) await p.stand([at[0] + 3, at[1] + 0.3, at[2] + (p === a ? 0 : 1.5)], at);
    await Bun.sleep(4000);
    await seat(a, n, 0);
    await seat(b, n, other);
    if (title === 'car') await b.press('KeyV');
    await a.ask('module("zombies").siege(true)');
    const end = Date.now() + 150000;
    let most = 0, last = '', shots = 0;
    while (Date.now() < end) {
      const now = await state(a, n, slots), count = now.filter(Boolean).length;
      if (String(now) !== last) { last = String(now); console.log(`     ${title}: places ${last}, vehicle ${await a.ask(`${v}.hp`)} hp, Anna ${await a.ask('module("weapons").hp')}`); }
      if (count > most) { most = count; await Promise.all([a.shot(`mounts-${title}-${count}-own`), b.shot(`mounts-${title}-${count}-other`)]); shots++; }
      if (title === 'btr' ? now[5] : count >= 2) break;
      await Bun.sleep(300);
    }
    check(most > 1, `${title}: ${most} at once on it`);
    await Bun.sleep(title === 'btr' ? 3500 : 300);
    const now = await state(a, n, slots);
    for (const id of now.filter(Boolean)) {
      const [p, q] = (await Promise.all([a, b].map((x) => x.ask(`${v}.transform.affine_inverse() * module("zombies").all[${id}].draw`)))).map(vec), d = Math.hypot(...p.map((x, i) => x - q[i]));
      check(d < 0.15, `${title}: zombie ${id} is at one place of the vehicle on both pages, ${d.toFixed(2)} m apart`);
    }
    await a.count(`${title}: they are on it`);
    await b.count(`${title}: they are on it`);
    await Promise.all([a.shot(`mounts-${title}-up-own`), b.shot(`mounts-${title}-up-other`)]);
    console.log(`     ${title}: ${await a.ask(`${v}.hp`)} hp`);
    // the way out of the driver: gas, then the brake and the wheel
    await a.page.key('KeyW', true);
    await Bun.sleep(title === 'btr' ? 6000 : 4000);
    await b.shot(`mounts-${title}-drives`);
    console.log(`     ${title}: ${(3.6 * Number(await a.ask(`${v}.velocity.length()`))).toFixed(0)} km/h, places ${await state(a, n, slots)}`);
    await a.page.key('KeyA', true);
    await Bun.sleep(1200);
    await a.page.key('KeyA', false);
    await a.page.key('KeyW', false);
    await a.page.key('Space', true);
    await Bun.sleep(700);
    await b.shot(`mounts-${title}-brakes`);
    await Bun.sleep(2300);
    await a.page.key('Space', false);
    await Bun.sleep(1700);                // the last ones can still fall; new ones climb when it stands
    const rest = (await state(a, n, slots)).filter((id) => id && now.includes(id)).length;
    check(rest === 0, `${title}: gas, wheel and brake threw them off, ${rest} left`);
    if (title === 'car') {
      // they beat it until it does not drive: both stay in it, and throw off who pulls them out
      const until = Date.now() + 170000;
      let hp = 600, said = 0;
      while (hp > 30 && Date.now() < until) {
        for (const [p, k] of [[a, 0], [b, other]]) {
          if ((await p.ask('module("net").alive')) !== 'true') continue;
          if ((await p.ask('module("vehicles").pulls.own == null')) !== 'true') await p.press('KeyF');
          else if ((await p.ask('module("vehicles").seat_state().get("s", -1)')) === '-1') { const c = vec(await a.ask(`${v}.position`)); await p.stand([c[0] + 2.2, c[1] + 0.3, c[2]], c); await p.ask(`module("vehicles").seats.sit(${n}, ${k})`); }
        }
        hp = Number(await a.ask(`${v}.hp`));
        if (Date.now() - said > 5000) { said = Date.now(); console.log(`     car: ${hp} hp, places ${await state(a, n, slots)}, Anna ${await a.ask('module("weapons").hp')}`); }
        await Bun.sleep(400);
      }
      check(hp === 30, `the car is broken: ${hp} hp`);
      await Promise.all([a.shot('mounts-car-broken-own'), b.shot('mounts-car-broken-other')]);
      await a.page.key('KeyW', true); await Bun.sleep(2500);
      check(Number(await a.ask(`${v}.velocity.length()`)) < 0.5, `the gas does nothing: ${await a.ask(`${v}.velocity.length()`)} m/s, seat ${await a.ask('module("vehicles").seat_state().get("s", -1)')}`);
      await a.page.key('KeyW', false);
    }
    await a.ask('module("vehicles").seats.leave()');
    await b.ask('module("vehicles").seats.leave()');
    await Bun.sleep(1500);
  }
  const faults = [a, b].flatMap((p) => p.page.log.flatMap(([, t], i, log) => /SCRIPT ERROR/.test(t) ? [`${p.name}: ${[t, ...log.slice(i + 1, i + 4).map(([, x]) => x)].join(' | ').slice(0, 500)}`] : []));
  check(faults.length === 0, `${faults.length} script errors`);
  for (const t of new Set(faults)) console.log(`     ${t}`);
}

// (#233) Anna drives, Boris sits behind her or at the gun
async function brute() {
  const a = await player('Anna', [1280, 720]), b = await player('Boris', [1280, 720]), carl = o.late ? await player('Carl', [1280, 720]) : null;
  const vec = (t) => t.replace(/[()]/g, '').split(',').map(Number);
  for (const p of [a, b]) await p.ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  const btr = o.what === 'btr';
  let n = Number(o.car);
  if (btr) for (let c = 0, all = Number(await a.ask('module("vehicles").list.size()')); c < all; c++) if ((await a.ask(`module("vehicles").kind(${c})`)) === '1') n = c;      // the last one is far from house 16
  const v = `module("vehicles").list[${n}]`, z = 'module("zombies")', seats = btr ? [0, 2] : [0, 4];
  const home = vec(await a.ask(`${v}.position`));
  for (const [i, p] of [a, b].entries()) await p.stand([home[0] + 3, home[1] + 0.3, home[2] + 1.5 * i], home);
  await Bun.sleep(5000);
  const sit = async (p, s) => { if ((await p.ask('module("net").alive')) === 'true' && (await p.ask('module("vehicles").pulls.own == null')) !== 'true') await p.press('KeyF');
    else if ((await p.ask('module("vehicles").seat_state().get("s", -1)')) === '-1' && (await p.ask('module("vehicles").seats.thrown.is_empty()')) === 'true') { const c = vec(await a.ask(`${v}.position`)); await p.stand([c[0] + 2.4, c[1] + 0.3, c[2]], c); await p.ask(`module("vehicles").seats.sit(${n}, ${s})`); } };
  for (let i = 0; i < 4; i++) { await sit(a, seats[0]); await sit(b, seats[1]); await Bun.sleep(900); }
  if (!btr) await b.press('KeyV');
  if (o.do) for (const p of [a, b]) await p.ask(`${z}.brain.set("wish", ${['swing', 'lift', 'gun'].indexOf(o.do)})`);
  await a.ask(`${z}.siege(true)`);
  const seen = { hit: 0, off: 0 };
  const heave = async (p) => vec(await p.ask(`${z}.heaves.probe()`));       // [zombie, vehicle, do, step], −1 = none
  const end = Date.now() + 240000;
  let last = '', said = 0;
  while (Date.now() < end) {
    await sit(a, seats[0]); await sit(b, seats[1]);
    const h = await heave(a);
    if (String(h) !== last) { last = String(h); console.log(`     heave ${last}, vehicle ${await a.ask(`${v}.hp`)} hp, up ${await a.ask(`${v}.basis.y.y`)}, Anna ${await a.ask('module("weapons").hp')}`); }
    if (Date.now() - said > 8000) { said = Date.now(); console.log(`     ${await a.ask(`${z}.all.values().size()`)} zombies, Anna ${await a.ask('module("weapons").hp')}, seat ${await a.ask('module("vehicles").seat_state().get("s", -1)')}, brutes ${await a.ask(`${z}.brain.brutes()`)}`); }
    if (h[0] < 0) { await Bun.sleep(200); continue; }
    if (carl) {
      const c = vec(await a.ask(`${v}.position`));
      await carl.stand([c[0] + 6, c[1] + 0.3, c[2] + 7], c);
      await carl.ask('module("net").play("Carl", 0, {})');
      for (let i = 0; i < 60 && (await carl.ask('module("net").my_id')) === '0'; i++) await Bun.sleep(30);
      for (let i = 0; i < 12; i++) {
        const [driver, late] = await Promise.all([a, carl].map((p) => p.ask(`[${z}.heaves.probe(), ${v}.position, ${v}.basis.y.y, module("net").server_time()]`)));
        console.log(`     driver ${driver}\n     late   ${late}`);
        if (i % 3 === 0) { await carl.stand([c[0] + 6, c[1] + 0.3, c[2] + 7], [c[0], c[1] + 1, c[2]]); await carl.shot(`brute-late-${i / 3}`); }
        await Bun.sleep(150);
      }
    }
    const name = `brute-${['swing', 'lift', 'gun'][h[2]]}`, from = vec(await a.ask(`${v}.position`));
    await Promise.all([a.shot(`${name}-winds-own`), b.shot(`${name}-winds-other`)]);
    const way = [], till = Date.now() + 5000;
    for (let i = 0; Date.now() < till; i++) {
      if (i % 6 === 0 && i < 36) await Promise.all([a.shot(`${name}-${i / 6}-own`), b.shot(`${name}-${i / 6}-other`)]);
      const at = vec(await a.ask(`${v}.position`));
      way.push(`${(at[0] - from[0]).toFixed(1)} ${(at[1] - from[1]).toFixed(1)} ${(at[2] - from[2]).toFixed(1)} up ${Number(await a.ask(`${v}.basis.y.y`)).toFixed(1)} mine ${await a.ask(`${v}.is_mine()`)}`);
      await Bun.sleep(60);
    }
    console.log(`     ${way.join(' | ')}`);
    const to = vec(await a.ask(`${v}.position`)), up = Number(await a.ask(`${v}.basis.y.y`)), same = vec(await b.ask(`${v}.position`)), d = Math.hypot(to[0] - from[0], to[2] - from[2]);
    console.log(`     ${name}: ${d.toFixed(1)} m, up ${up.toFixed(2)}, ${await a.ask(`${v}.hp`)} hp, gun broken ${await a.ask(`${v}.gun_broken`)}, Anna ${await a.ask('module("weapons").hp')}, Boris ${await b.ask('module("weapons").hp')}, pages ${Math.hypot(...to.map((x, i) => x - same[i])).toFixed(2)} m apart`);
    await b.count(name);
    await Promise.all([a.shot(`${name}-after-own`), b.shot(`${name}-after-other`)]);
    const hit = up < 0.5 || (await a.ask(`${v}.gun_broken`)) === 'true' || (!btr && Number(await a.ask(`${v}.hp`)) <= 30);
    if (!hit) { seen.off++; continue; }
    seen.hit++;
    break;
  }
  check(seen.hit > 0, `a Brute hit the vehicle (${seen.off} broken off)`);
  // hands: with the dead around it is a fight, so the siege ends first
  await a.ask(`${z}.siege(false)`);
  await Bun.sleep(2500);
  for (let round = 0; round < 6; round++) {
    for (let i = 0; i < 40 && (await a.ask('module("net").alive')) !== 'true'; i++) await Bun.sleep(500);      // the horde is still there
    const act = Number(await a.ask(`module("vehicles").work.what(${n})`));
    if (act < 0) break;
    for (const p of [a, b]) if ((await p.ask('module("vehicles").seat_state().get("s", -1)')) !== '-1') { await p.press('KeyF'); await Bun.sleep(1200); }
    const c = vec(await a.ask(`${v}.position`)), x = vec(await a.ask(`${v}.basis.x`)), f = Math.hypot(x[0], x[2]) || 1;
    const side = [c[0] - (btr ? 2.4 : 1.8) * x[0] / f, c[1] + 0.2, c[2] - (btr ? 2.4 : 1.8) * x[2] / f];
    await a.stand(side, [c[0], c[1] + 0.6, c[2]]);
    await Bun.sleep(1500);
    await a.page.key('KeyF', true);
    await Bun.sleep(1500);
    await a.shot(`brute-hands-${act}`);
    await Bun.sleep([6500, 8500, 10500][act]);
    await a.page.key('KeyF', false);
    await Bun.sleep(1000);
    const done = Number(await a.ask(`module("vehicles").work.what(${n})`)) !== act;
    if (!done && round < 5) { console.log(`     hands ${act}: broken off, Anna ${await a.ask('module("weapons").hp')}`); continue; }
    check(done, `hands ${['put it on its wheels', 'mended the gun', 'mended the engine'][act]}: up ${await a.ask(`${v}.basis.y.y`)}, ${await a.ask(`${v}.hp`)} hp`);
    await a.shot(`brute-hands-${act}-done`);
  }
  const faults = [a, b].flatMap((p) => p.page.log.flatMap(([, t], i, log) => /SCRIPT ERROR/.test(t) ? [`${p.name}: ${[t, ...log.slice(i + 1, i + 4).map(([, x]) => x)].join(' | ').slice(0, 500)}`] : []));
  check(faults.length === 0, `${faults.length} script errors`);
  for (const t of new Set(faults)) console.log(`     ${t}`);
}

async function pull() {
  const a = await player('Anna', [1280, 720]), b = await player('Boris', [960, 540]);
  const sits = (p) => p.ask('module("vehicles").seat_state().get("s", -1)');
  const sit = async (p, s) => { for (let i = 0; i < 6 && (await sits(p)) !== String(s); i++) { await p.ask(`module("vehicles").seats.sit(${car}, ${s})`); await Bun.sleep(1200); } check((await sits(p)) === String(s), `${p.name} sits on seat ${s}`); };
  const vec = (t) => t.replace(/[()]/g, '').split(',').map(Number);
  const car = Number(o.car), v = `module("vehicles").list[${car}]`, pulls = 'module("vehicles").pulls';
  for (const p of [a, b]) await p.ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
  const at = vec(await a.ask(`${v}.position`));
  for (const p of [a, b]) await p.stand([at[0] + 3, at[1] + 0.3, at[2] + (p === a ? 0 : 2)], at);
  await Bun.sleep(4000);
  for (const p of [a, b]) await p.ask('module("weapons").set("always_active", true)');
  await sit(a, 0);
  await sit(b, 4);
  await b.press('KeyV');
  await a.ask('module("zombies").siege(true)');
  const step = async (p) => Number(await p.ask(`${pulls}.probe()[0]`));
  const seen = [], began = Date.now();
  const until = async (p, want, ms, each) => { const end = Date.now() + ms; let s; while (Date.now() < end) { s = await step(p); if (s !== seen.at(-1)) { seen.push(s); console.log(`     ${((Date.now() - began) / 1000).toFixed(1)} s: step ${s}, health ${await a.ask('module("weapons").hp')}`); } if (want.includes(s)) return true; await each?.(); await Bun.sleep(40); } return false; };
  const same = async (what) => {
    const id = await a.ask('module("net").my_id'), z = await a.ask(`${pulls}.probe()[1]`);
    const [own, other, za, zb] = await Promise.all([a.ask('player.position'), b.ask(`module("players").list[${id}].actor.position`), a.ask(`module("zombies").all[${z}].draw`), b.ask(`module("zombies").all[${z}].draw`)]).then((r) => r.map(vec));
    const d = (p, q) => Math.hypot(...p.map((x, i) => x - q[i]));
    check(d(own, other) < 0.15 && d(za, zb) < 0.15, `${what}: the two pages differ by ${d(own, other).toFixed(2)} m for him, ${d(za, zb).toFixed(2)} m for the zombie`);
  };
  const turns = ['friend', 'key'];             // the friend first: later the dead have hurt him
  let others = 0;
  while (turns.length) {
    const turn = turns.shift();
    let rounds = 0;
    check(await until(a, [0], 150000, async () => { for (const [p, i] of [[a, 0], [b, 4]]) if ((await sits(p)) === '-1' && (await p.ask('module("net").alive')) === 'true') { await p.stand([at[0] + 2.2, at[1] + 0.3, at[2] + i / 2], at); await p.ask(`module("vehicles").seats.sit(${car}, ${i})`); await Bun.sleep(900); if (p === b) await b.press('KeyV'); } if (++rounds % 60 === 0) { await b.shot(`pull-${turn}-ring`); console.log(`     health ${await a.ask('module("weapons").hp')}, ${await a.ask('module("zombies").all.size()')} zombies, places ${await a.ask('module("zombies").brain.ring.places')}, seat ${await sits(a)}`); } }), `${turn}: the dead stand round the car and warn`);
    await Bun.sleep(300);
    await a.count('the warning');
    await Promise.all([a.shot(`pull-${turn}-warn-own`), b.shot(`pull-${turn}-warn-seen`)]);
    if (!await until(a, [1], 60000)) { check(false, `${turn}: he is pulled out`); break; }
    const mine = (await a.ask(`${pulls}.list.values()[0].id`)) === (await a.ask('module("net").my_id'));
    if (!mine) {                      // the other one: he frees himself, and this turn begins again
      console.log(`     ${turn}: it has Boris`);
      if (await until(b, [2], 5000)) { await Bun.sleep(300); await b.press('KeyF'); }
      await until(b, [-1], 8000);
      if (++others < 3) turns.unshift(turn);
      continue;
    }
    await Promise.all([a.shot(`pull-${turn}-drag-own`), b.shot(`pull-${turn}-drag-seen`)]);
    check(await until(a, [2], 5000), `${turn}: he lies`);
    await Bun.sleep(300);
    await a.count('on the ground');
    await same('on the ground');
    await Promise.all([a.shot(`pull-${turn}-pin-own`), b.shot(`pull-${turn}-pin-seen`)]);
    await Bun.sleep(1800);
    if (turn === 'key') {
      await a.press('KeyF');
      check(await until(a, [3], 1500), 'the key throws it off');
      await Bun.sleep(250);
      await Promise.all([a.shot('pull-key-throw-own'), b.shot('pull-key-throw-seen')]);
    } else {
      const z = await b.ask(`${pulls}.probe()[1]`);
      await b.press('KeyF');
      await Bun.sleep(900);
      // a place 6 m away with a free line to the zombie: the others stand round them
      const it = vec(await b.ask(`module("zombies").all[${z}].draw + Vector3(0, 0.7, 0)`));
      for (let k = 0; k < 24; k++) {
        const beside = [it[0] + 6 * Math.sin(k * 0.262), it[1] - 0.6, it[2] + 6 * Math.cos(k * 0.262)], eye = [beside[0], beside[1] + 1.6, beside[2]];
        const free = (await b.ask(`ray(Vector3(${eye}), Vector3(${it}), 17).is_empty()`)) === 'true';
        if (free && Number(await b.ask(`module("zombies").hit(Vector3(${eye}), Vector3(${it})).get("id", 0)`)) === Number(z)) { await b.stand(beside, it); break; }
        if (k === 23) console.log('     no free line for Boris');
      }
      await Bun.sleep(350);
      await b.shot('pull-friend-aims');
      const had = await b.ask('module("weapons").ammo[module("weapons").current]');
      await b.mouse('mousePressed'); await Bun.sleep(600); await b.mouse('mouseReleased');
      console.log(`     Boris: rounds ${had} -> ${await b.ask('module("weapons").ammo[module("weapons").current]')}, health ${await b.ask('module("weapons").hp')}`);
      check(await until(a, [4], 2500), 'a shot of the friend frees him');
      await b.shot('pull-friend-free-seen');
    }
    check(await until(a, [-1], 5000), `${turn}: it is over`);
    await Bun.sleep(300);
    await a.shot(`pull-${turn}-after-own`);
    check((await a.ask('player.seat')) === '<null>' || (await a.ask('player.seat == null')) === 'true', `${turn}: he has control`);
    if (turns.length) { await sit(a, 0); }
  }
  console.log(`     steps: ${seen}`);
  const faults = [a, b].flatMap((p) => p.page.log.flatMap(([, t], i, log) => /SCRIPT ERROR/.test(t) ? [`${p.name}: ${[t, ...log.slice(i + 1, i + 4).map(([, x]) => x)].join(' | ').slice(0, 500)}`] : []));
  check(faults.length === 0, `${faults.length} script errors`);
  for (const t of new Set(faults)) console.log(`     ${t}`);
}

for (const signal of ['SIGTERM', 'SIGINT']) process.on(signal, () => { for (const p of pages) p.close(); srv.kill(); process.exit(1); });

const log = openSync(join(o.out, 'server.log'), 'w');
const env = { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: '127.0.0.1:8807', K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_FRONT: '0', K16_HORDE: '0', K16_SIEGE_FAST: '1', ...(o.brute ? { K16_SIEGE_WAVE: '3' } : {}) };
const srv = spawn(o.binary ?? join(o.server, 'target/debug/k16-server'), [], { env, cwd: o.server, stdio: ['ignore', log, log] });
const web = serve(o.root, { port: PORT });
try {
  await Bun.sleep(1200);
  if (o.ports) await ports();
  if (o.pull) await pull();
  if (o.hull) await hull();
  if (o.mounts) await mounts();
  if (o.brute) await brute();
} finally {
  for (const p of pages) p.close();
  srv.kill();
  web.stop(true);
}
console.log(bad ? `${bad} WRONG` : 'all good');
process.exit(bad ? 1 : (process.exitCode ?? 0));
