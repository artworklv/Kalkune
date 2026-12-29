#!/usr/bin/env bun
// The seats of the vehicles with two pages on a private server and real keys: LOOK at the pictures in build/seats.
//   seats.mjs --server <dir of the server repository> --binary <k16-server> --profile <dir of agent_queue.py> --ports      the firing ports of the BTR (#184)
import { spawn } from 'node:child_process';
import { mkdirSync, openSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, binary: { type: 'string' }, profile: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/seats') },
  ports: { type: 'boolean' }, only: { type: 'string', default: '1,3,4,5,6,7' } } });
const PORT = 5197, WS = 'ws://127.0.0.1:8797/ws';
mkdirSync(o.out, { recursive: true });
let bad = 0;
const check = (ok, what) => { console.log(`${ok ? 'ok   ' : 'WRONG'} ${what}`); if (!ok) bad++; };

/** A page with its hands: `ask` runs a GDScript expression, `press` a real key, `shot` a picture. */
async function player(name, size) {
  const page = await open(`http://127.0.0.1:${PORT}/?debug&join=${name}&server=${WS}`, { profile: join(o.profile, name), size });
  const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
  const p = {
    page, ask, name,
    press: async (code, ms = 70) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); },
    mouse: (type, button = 'left') => page.send('Input.dispatchMouseEvent', { type, x: size[0] / 2, y: size[1] / 2, button, clickCount: 1 }),
    shot: (file) => page.shot(join(o.out, `${file}.png`)),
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
    await a.press('KeyQ');
    await Bun.sleep(700);
    check((await a.ask('module("vehicles").seat_state().get("port", false)')) === 'true', `seat ${seat}: Q puts the gun into the port`);
    await a.press('Digit1');
    await Bun.sleep(1200);
    // the other page stands 5 m before the port, beside the line of fire
    const mid = Number(await a.ask(`${v}.kind.ports[${seat}].middle`)), ball = (await a.ask(`${v}.kind.ports[${seat}].at`)).replace(/[()]/g, '').split(',').map(Number), way = mid - 0.45 * Math.sign(mid || 1);
    await b.stand(await world(ball[0] - 2.2 * Math.sin(way), 0.1, ball[2] - 2.2 * Math.cos(way)), await world(...ball));
    await Bun.sleep(1500);
    await a.shot(`port-${seat}-own`);
    await b.shot(`port-${seat}-seen`);
    const me = `module("players").list[${await a.ask('module("net").my_id')}]`;
    const gun = (await b.ask(`${v}.transform.affine_inverse() * ${me}.actor.muzzle_world()`)).replace(/[()]/g, '').split(',').map(Number), out = Math.hypot(...gun.map((x, i) => x - ball[i]));
    check(out > 0.25 && out < 0.45, `seat ${seat}: the other page sees the muzzle ${out.toFixed(2)} m before the port`);
    await b.ask('module("weapons").select(4)');
    const had = Number(await a.ask('module("weapons").ammo[module("weapons").current]'));
    await a.mouse('mousePressed');
    await Bun.sleep(180);
    const flash = b.shot(`port-${seat}-fires`);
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
  for (const p of [a, b]) p.page.close();
}

const log = openSync(join(o.out, 'server.log'), 'w');
const env = { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: '127.0.0.1:8797', K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_FRONT: '0' };
const srv = spawn(o.binary ?? join(o.server, 'target/debug/k16-server'), [], { env, cwd: o.server, stdio: ['ignore', log, log] });
const web = serve(o.root, { port: PORT });
try {
  await Bun.sleep(1200);
  if (o.ports) await ports();
} finally {
  srv.kill();
  web.stop(true);
}
console.log(bad ? `${bad} WRONG` : 'all good');
process.exit(bad ? 1 : (process.exitCode ?? 0));
