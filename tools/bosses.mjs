#!/usr/bin/env bun
// The bosses of the counter attack (#192) in the web build: a page with real keys on a private server. LOOK at the pictures.
//   bosses.mjs --prepare --server <dir of the server repository> [--bosses glutton,brute] [--mates 0] [--sector sidings]
//   bosses.mjs --profile <dir of agent_queue.py> --tiles <dir> [the same options] [--late] [--hour 13]
//   bosses.mjs --look --profile <dir>      no server: pictures of each entrance from 3, 12 (the nearest place of a player) and 25 m, by day and by the torch, with the bars
// The first command needs no browser: a private server, and a bot that shuts the holes. It ends when one hole is left; its server goes on.
// The second one can run at the same time, or must follow in 9 min. The bot leaves, or `--mates` bots stay. The page raises the flare with F and holds the strongpoint:
// it shoots with the mouse, reloads with R and steps back with S. --late: a second page joins in the climb of the first boss.
import { spawn } from 'node:child_process';
import { mkdirSync, openSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, profile: { type: 'string' }, tiles: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/bosses') },
  prepare: { type: 'boolean' }, look: { type: 'boolean' }, bosses: { type: 'string', default: 'glutton,brute' }, mates: { type: 'string', default: '0' }, late: { type: 'boolean' }, sector: { type: 'string', default: 'sidings' }, hour: { type: 'string', default: '13' }, port: { type: 'string', default: '8931' } } });
const PORT = Number(o.port) + 100, WS = `ws://127.0.0.1:${o.port}/ws`, MAG = 30, CLIMB = 3.4, MOMENTS = [0.15, 0.7, 1.3, 1.9, 2.5, 3.1, 3.9];
const place = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')).sectors.find((s) => s.id === o.sector);
mkdirSync(o.out, { recursive: true });
const t0 = performance.now(), log = (text) => console.log(`${((performance.now() - t0) / 1000).toFixed(1).padStart(6)} s  ${text}`);
let bad = 0;
const check = (ok, what) => { log(`${ok ? 'ok   ' : 'WRONG'} ${what}`); if (!ok) bad++; };

const pages = [];      // all of them close at the end, also one that still loads
async function player(name, size) {
  const page = await open(`http://127.0.0.1:${PORT}/?debug&join=${name}&server=${WS}${o.tiles ? `&tiles=http://127.0.0.1:${PORT}/town` : ''}`, { profile: join(o.profile, name), size });
  pages.push(page);
  const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
  const p = {
    page, ask,
    state: async () => JSON.parse(await page.eval(`(kalkune.debug('{}'), kalkune.answer)`)),
    press: async (code, ms = 70) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); },
    mouse: (type, button = 'left') => page.send('Input.dispatchMouseEvent', { type, x: size[0] / 2, y: size[1] / 2, button, clickCount: 1 }),
    async turn(at, to, up = 1.0) {
      const [dx, dy, dz] = [to[0] - at[0], to[1] + up - at[1] - 1.6, to[2] - at[2]];
      await ask(`[player.set("yaw", ${Math.atan2(-dx, -dz)}), player.set("pitch", ${Math.atan2(dy, Math.hypot(dx, dz))})]`);
    },
  };
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 90000);
  await page.click();
  await ask('module("weapons").set("always_active", true)');      // no mouse is in this browser
  return p;
}
/** Each boss in the yard of house 16: the events of the server come from here. */
async function look() {
  const web = serve(o.root), page = await open(`http://127.0.0.1:${web.port}/?debug&server=ws://127.0.0.1:9`, { profile: o.profile, size: [1280, 720], expected: /WARNING: net: |no server at/ });
  const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`), now = async () => Number(await ask('module("net").server_time()'));
  const send = (ev) => ask(`module("net").event.emit(str_to_var(${JSON.stringify(JSON.stringify(ev))}))`);
  const [x, z] = [-23.75, 18.25], names = { 7: 'The Brute', 8: 'The Weeper', 9: 'The Glutton' };
  let id = 0;
  try {
    await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
    await ask('module("net").playout.arrive(1000.0, Engine.get_singleton("Time").get_ticks_usec() / 1000000.0)');
    await ask('module("zombies").horde.load_models()');
    await page.until(async () => (await ask('module("zombies").horde.ready_to_draw')) === 'true', 120000);
    await ask('module("net").set("my_id", 0)');
    await ask('module("audio").load_siege()');
    const floor = async (a, b) => Number(await ask(`world.ray(Vector3(${a},40,${b}),Vector3(${a},-60,${b}),1).position.y`)), y = await floor(x, z);
    for (const [light, hour] of [['day', 12], ['night', 23]]) for (const far of [12, 3, 25]) for (const k of [7, 8, 9]) {
      if (light === 'night' && far !== 12) continue;
      await ask('module("zombies").clear()');
      await ask(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
      const side = 0.35, ex = x + Math.sin(side) * far, ez = z + Math.cos(side) * far, ey = await floor(ex, ez);
      await ask(`player.place(Vector3(${ex}, ${ey}, ${ez}), ${side})`);
      await ask(`player.set("pitch", ${Math.atan2(y + 0.9 - ey - 1.6, far)})`);
      if (light === 'night') await ask('module("weapons").light_torch()');
      await Bun.sleep(900);
      const at = (await now()) + 0.1, hole = ++id, boss = ++id, files = [], played = await ask('module("audio").played');
      await send({ t: 'burrow', b: [{ id: hole, p: [x, y, z], r: 1.4, g: 0, st: 'open', at }] });
      await send({ t: 'zspawn', z: [{ id: boss, k, v: 3, p: [x, y, z], yaw: Math.PI + side, hp: 800, max: 800, lost: 0, how: 1, own: 0, b: hole, up: at, ready: at + CLIMB }] });
      for (const m of [0.15, 0.7, 1.3, 1.9, 2.5, 3.1, 3.7, 4.6, 6]) {
        while ((await now()) < at + m) await Bun.sleep(4);
        if (m === 3.7) await send({ t: 'burrow', b: [{ id: hole, p: [x, y, z], r: 1.4, g: 0, st: 'closed', at }] });
        const f = join(o.out, `_look-${files.length}.png`);
        await page.shot(f);
        files.push(f);
      }
      await Bun.$`magick montage ${files} -crop 640x427+230+110 +repage -resize 560x -tile 3x -geometry +2+2 -quality 84 ${join(o.out, `look-${names[k].slice(4)}-${far}m-${light}.webp`)}`;
      const heard = await ask('module("audio").played');
      log(`${names[k]} ${far} m ${light}: sounds before ${played.length}, after ${heard}`);
    }
  } finally { page.close(); web.stop(true); }
}
const stageOf = (s) => s.stats.sectors.stages.find((x) => x[0] === o.sector)?.[1];
const rows = async (p) => {
  const out = [], n = Number(await p.ask('module("hud").sector._bosses.get_child_count()'));
  for (let i = 0; i < n; i++) { const r = `module("hud").sector._bosses.get_child(${i})`; out.push((await p.ask(`[${r}.id, ${r}.title.text, ${r}.want, ${r}.shut]`)).replace(/[[\]"]/g, '').split(', ')); }
  return out;
};

const mates = Number(o.mates), pids = join(o.out, 'pids.json');
if (o.prepare) {
  rmSync(join(o.out, 'go'), { force: true });
  const file = openSync(join(o.out, 'server.log'), 'w'), dir = resolve(o.server), botLog = join(o.out, 'bots.log');
  const srv = spawn(join(dir, 'target/debug/k16-server'), [], { env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${o.port}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_BOSSES: o.bosses }, cwd: dir, stdio: ['ignore', file, file], detached: true });
  await Bun.sleep(1200);
  const bots = spawn('bun', ['tools/zombie_bot.mjs', WS, String(Math.max(1, mates)), '1', `--origin=http://127.0.0.1:${PORT}`, `--free=${o.sector}`, '--no-flare', `--hold=${resolve(o.out, 'go')}`], { cwd: dir, stdio: ['ignore', openSync(botLog, 'w'), 'ignore'], detached: true });
  writeFileSync(pids, JSON.stringify([srv.pid, bots.pid]));
  while (!/a hole is shut/.test(readFileSync(botLog, 'utf8'))) { if (bots.exitCode !== null || performance.now() - t0 > 400000) throw new Error(`the bot does not get on: ${readFileSync(botLog, 'utf8')}`); await Bun.sleep(500); }
  log('one hole is left');
  process.exit(0);
}
if (o.look) { await look(); process.exit(process.exitCode ?? 0); }
const [srv, bot] = JSON.parse(readFileSync(pids, 'utf8')), stop = (pid) => { try { process.kill(pid); } catch {} };
const web = serve(o.root, { port: PORT, tiles: o.tiles });
let a = null;
writeFileSync(join(o.out, 'go'), '');
try {
  a = await player('Anna', [1280, 720]);
  const sp = place.sp.p, near = place.breach[0].p, d = Math.hypot(near[0] - sp[0], near[2] - sp[2]);
  // between the strongpoint and the first breach place: a boss needs 12 m
  const post = sp.map((c, k) => c + (near[k] - c) * Math.max(0, d - 17) / d);
  let s;
  await a.page.until(async () => { s = stageOf(await a.state()); return s?.n === 3; }, 300000);
  await a.ask(`player.place(Vector3(${post[0]}, ${post[1] + 25}, ${post[2]}), 0.0)`);
  await a.page.until(async () => (await a.ask(`module("territory").ready_at(${post[0]}, ${post[2]})`)) === 'true', 60000);
  const floor = Number(await a.ask(`world.ray(Vector3(${post[0]}, ${post[1] + 20}, ${post[2]}), Vector3(${post[0]}, ${post[1] - 20}, ${post[2]}), 1).position.y`));
  if (!mates) { stop(bot); log('the bot leaves: the page is alone'); }
  // the flare, with the use key
  await a.ask(`player.place(Vector3(${sp[0] + 2}, ${sp[1] + 1.5}, ${sp[2]}), 0.0)`);
  await Bun.sleep(1500);
  await a.press('KeyF', 6200);
  await a.page.shot(join(o.out, 'flare.png'));
  await a.ask(`player.place(Vector3(${post[0]}, ${floor + 0.05}, ${post[2]}), 0.0)`);
  await a.ask(`module("environment").set_env({"hour":${o.hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
  await a.press('Digit1');
  await a.page.until(async () => { s = stageOf(await a.state()); return s?.left > 0 || s?.n === 4; }, 15000);
  await a.page.until(async () => { s = stageOf(await a.state()); return s?.n === 4; }, 60000);
  log(`the counter attack: ${s.zombies} zombies, ${s.lives} lives`);

  const seen = new Map();
  let fires = false, shots = 0, late = o.late, over = null, deaths = 0, was = true, most = 1, lit = 0;
  const hold = async (on) => { if (on !== fires) { fires = on; await a.mouse(on ? 'mousePressed' : 'mouseReleased'); } };
  for (const end = Date.now() + 400000; Date.now() < end && !over;) {
    const st = await a.state();
    s = stageOf(st);
    if (!s || s.why || s.n !== 4) { over = s?.why ?? (s ? `stage ${s.n}` : 'free'); break; }
    if (was && !st.alive) { deaths++; await a.page.shot(join(o.out, `dead-${deaths}.png`)); }
    was = st.alive;
    if (!st.alive) { await hold(false); await Bun.sleep(300); continue; }
    if (Math.hypot(st.at[0] - post[0], st.at[2] - post[2]) > 90) await a.ask(`player.place(Vector3(${post[0]}, ${floor + 0.05}, ${post[2]}), 0.0)`);
    if (Date.now() > lit) { lit = Date.now() + 5000; await a.ask(`module("environment").set_env({"hour":${o.hour}.0,"rate":0.0,"weather":"clear"}, true, false)`); }
    const list = st.stats.zombies.near;
    let boss = null;
    for (const id of s.boss ?? []) {
      if (seen.has(id)) continue;
      const z = `module("zombies").all`;
      if ((await a.ask(`${z}.has(${id})`)) !== 'true') continue;
      const row = JSON.parse(await a.ask(`[${z}[${id}].k, ${z}[${id}].mode, ${z}[${id}].draw.x, ${z}[${id}].draw.y, ${z}[${id}].draw.z]`));
      boss = [id, row[0], row[1], row.slice(2)];
    }
    if (boss) {
      seen.set(boss[0], boss[1]);
      await hold(false);
      const at = boss[3], ready = Number(await a.ask(`module("zombies").all[${boss[0]}].ready`));
      log(`boss ${boss[1]} ${boss[2] === 7 ? 'rises' : 'is there'} ${Math.hypot(at[0] - st.at[0], at[2] - st.at[2]).toFixed(0)} m away`);
      await a.turn(st.at, at, 0.9);
      const files = [];
      let join2 = null;
      if (late) { late = false; join2 = player('Boris', [960, 540]).then((p) => { log('the late page plays'); return p; }).catch((e) => check(false, `the late page: ${e}`)); }
      for (const m of MOMENTS) {
        for (;;) { const now = Number(await a.ask('module("net").server_time()')); if (now >= ready - CLIMB + m) break; await Bun.sleep(8); }
        const bar = (await rows(a)).find((r) => Number(r[0]) === boss[0]), now = Number(await a.ask('module("net").server_time()')) - ready + CLIMB;
        if (bar && Math.abs(now - 2.15) > 0.12) check((bar[3] === 'true') === (now < 2.15), `${now.toFixed(2)} s: the bar of ${bar[1]} is ${bar[3] === 'true' ? 'grey' : 'red'}`);
        const f = join(o.out, `_${boss[1]}-${files.length}.png`);
        await a.page.shot(f);
        files.push(f);
      }
      await Bun.$`magick montage ${files} -resize 640x -tile 3x -geometry +2+2 -quality 84 ${join(o.out, `boss-${boss[1]}.webp`)}`;
      await Bun.$`cp ${files[3]} ${join(o.out, `boss-${boss[1]}-grey.png`)}`;
      await Bun.$`cp ${files[6]} ${join(o.out, `boss-${boss[1]}-red.png`)}`;
      continue;
    }
    const aim = list.filter((z) => z[2] !== 7 || z[1] < 7)[0];
    if (!aim) { await hold(false); await Bun.sleep(100); continue; }
    const far = Math.hypot(aim[3][0] - st.at[0], aim[3][2] - st.at[2]);
    await a.turn(st.at, aim[3], aim[1] === 3 || aim[5] & 24 ? 0.25 : 1.05);
    const ammo = Number(await a.ask('module("weapons").ammo[module("weapons").current]'));
    if (ammo === 0) { await hold(false); await a.press('KeyR'); shots += MAG; } else await hold(far < 45);
    await a.page.key('KeyS', far < 7);
    if ((s.boss?.length ?? 0) > most) { most = s.boss.length; await a.page.shot(join(o.out, `bars-${most}.png`)); log(`the bars: ${JSON.stringify(await rows(a))}`); }
    await Bun.sleep(30);
  }
  await hold(false);
  await a.page.key('KeyS', false);
  log(`over: ${over}; ${seen.size} bosses, ${deaths} deaths`);
  await Bun.sleep(700);
  await a.page.shot(join(o.out, 'over.png'));
  check(seen.size === o.bosses.split(',').length, `${seen.size} bosses came`);
  check((await rows(a)).length === 0, 'no bar stays');
  const st = await a.state();
  check(['won', 'free'].includes(over) || !stageOf(st), `the sector is free: ${over}`);
  console.log(readFileSync(join(o.out, 'server.log'), 'utf8').split('\n').filter((l) => /boss|over|pan/.test(l)).join('\n'));
} finally {
  for (const p of pages) p.close();
  stop(bot);
  stop(srv);
  web.stop(true);
}
console.log(bad ? `${bad} WRONG` : 'all good');
process.exit(bad ? 1 : (process.exitCode ?? 0));
