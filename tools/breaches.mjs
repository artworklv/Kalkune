#!/usr/bin/env bun
// The dead break into a flat of house 16 (#190): a page with real keys on a private server. LOOK at the pictures.
//   breaches.mjs --server <dir of the server repository, built> --profile <dir of agent_queue.py> [--tiles <dir>] [--out <dir>]
//     [--door 92] [--hour 13] [--hold] [--late] [--room 1.9] [--side -1] [--time 150]
// The player stands `room` m behind the flat door --door and waits for a siege. --hold: he holds the leaf with the use key.
// --late: a second page comes when the first door is broken. The first page, which moves the dead, goes away after blow 2 on the next door.
import { spawn } from 'node:child_process';
import { mkdirSync, openSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, profile: { type: 'string' }, tiles: { type: 'string' }, out: { type: 'string', default: 'build/breaches' }, port: { type: 'string', default: '8961' },
  door: { type: 'string', default: '92' }, hour: { type: 'string', default: '13' }, hold: { type: 'boolean' }, late: { type: 'boolean' }, room: { type: 'string', default: '1.9' }, side: { type: 'string', default: '-1' }, time: { type: 'string', default: '150' }, web: { type: 'string', default: join(ROOT, 'build/web') } } });
mkdirSync(o.out, { recursive: true });
const PORT = +o.port + 100, WS = `ws://127.0.0.1:${o.port}/ws`, dir = resolve(o.server), t0 = performance.now(), log = (text) => console.log(`${((performance.now() - t0) / 1000).toFixed(1).padStart(6)} s  ${text}`);
const [x, y, z, ax, az] = JSON.parse(readFileSync(join(dir, 'data/doors.json'), 'utf8')).site[+o.door];
const srv = spawn(join(dir, 'target/debug/k16-server'), [], { cwd: dir, stdio: ['ignore', openSync(join(o.out, 'server.log'), 'w'), 'ignore'],
  env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${o.port}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_FRONT: '0', K16_SIEGE_FAST: '1' } });
const web = serve(o.web, { port: PORT, tiles: o.tiles });
const page = await open(`http://127.0.0.1:${PORT}/?debug&join=Anna&server=${WS}${o.tiles ? `&tiles=http://127.0.0.1:${PORT}/town` : ''}`, { profile: o.profile, size: [1280, 720] });
const state = async () => JSON.parse(await page.eval(`(kalkune.debug('{}'), kalkune.answer)`));
const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`), doors = async () => (await state()).stats.zombies.doors;
try {
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await page.until(async () => (await ask('module("net").mode')) === 'play', 90000);
  await page.click();
  await ask('module("weapons").set("always_active", true)');      // no mouse is in this browser
  await ask(`module("environment").set_env({"hour":${o.hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
  // the flat is on the side where the walls are farther
  const deep = async (k) => +(await ask(`world.ray(Vector3(${x + az * k * 0.3},${y + 1},${z - ax * k * 0.3}),Vector3(${x + az * k * 8},${y + 1},${z - ax * k * 8}),1).get("position",Vector3(${x + az * k * 8},0,${z})).distance_to(Vector3(${x},${y + 1},${z}))`));
  const [a, b] = [await deep(1), await deep(-1)], k = +o.side, r = Math.min(+o.room, (k > 0 ? a : b) - 0.4), px = x + az * k * r, pz = z - ax * k * r, yaw = Math.atan2(px - x, pz - z);
  log(`the rooms behind the door: ${a.toFixed(1)} and ${b.toFixed(1)} m`);
  const stand = async () => { await ask(`player.place(Vector3(${px},${y + 0.05},${pz}),${yaw})`); await ask('player.set("pitch",-0.12)'); };
  await stand();
  await ask('module("weapons").light_torch()');
  await Bun.sleep(1500);
  await page.shot(join(o.out, 'before.png'));
  await ask('module("net").send({"t":"siege","on":true})');
  let was = '', n = 0, held = false, late = null;
  for (const end = Date.now() + 1000 * o.time; Date.now() < end; await Bun.sleep(15)) {
    const list = await doors(), own = list.find((d) => d[0] === +o.door), text = JSON.stringify(list.map((d) => d.slice(0, 8)));
    if (text !== was) { log(text); was = text; if (own) await page.shot(join(o.out, `${String(n++).padStart(2, '0')}-${own[2]}${own[7] ? '-broken' : ''}.png`)); }
    if (own?.[4].length && o.hold && !held) { held = true; await page.key('KeyF', true); await Bun.sleep(500); await page.shot(join(o.out, 'hold.png')); }
    if (o.late && !late && list.some((d) => d[7])) {
      late = await open(`http://127.0.0.1:${PORT}/?debug&join=Boris&server=${WS}${o.tiles ? `&tiles=http://127.0.0.1:${PORT}/town` : ''}`, { profile: join(o.profile, 'late'), size: [960, 540] });
      const look = async () => JSON.parse(await late.eval(`(kalkune.debug('{}'), kalkune.answer)`)).stats.zombies.doors.map((d) => d.slice(0, 8));
      await late.until(async () => late.log.some(([, t]) => /site: ready/.test(t)) && (await late.eval(`k16('module("net").mode')`)) === 'play', 240000);
      await Bun.sleep(1500);
      log(`the late page: ${JSON.stringify(await look())}`);
      log(`the first one: ${JSON.stringify((await doors()).map((d) => d.slice(0, 8)))}`);
      await late.eval(`k16('player.place(Vector3(${px},${y + 0.05},${pz}),${yaw})')`);
      await ask('module("net").send({"t":"rebuild","h":0})');
      for (const until = Date.now() + 90000; Date.now() < until; await Bun.sleep(20)) if ((await look()).some((d) => !d[7] && d[2] === 2)) break;
      log(`before the first page goes: ${JSON.stringify(await look())}`);
      page.close();
      let seen = '';
      for (const until = Date.now() + 20000; Date.now() < until; await Bun.sleep(20)) { const t = JSON.stringify(await look()); if (t !== seen) log(`alone: ${t}`); seen = t; }
      late.close();
      process.exit(0);
    }
    if (own?.[7]) { for (const s of [100, 200, 200, 300, 500, 700]) { await Bun.sleep(s); await page.shot(join(o.out, `${String(n++).padStart(2, '0')}-fall.png`)); } break; }
  }
  if (held) await page.key('KeyF', false);
  log(`zombies: ${JSON.stringify((await state()).stats.zombies.near)}`);
  await page.shot(join(o.out, 'end.png'));
  for (const [kind, text] of page.log) if (/ERROR|exception/i.test(`${kind} ${text}`)) console.log(kind, text.slice(0, 300));
} finally {
  page.close();
  web.stop(true);
  srv.kill();
}
