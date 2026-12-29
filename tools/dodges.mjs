#!/usr/bin/env bun
// Zombies dodge the fire of a player (#191), in the web build: LOOK at the pictures in build/dodges.
//   dodges.mjs --profile <dir of agent_queue.py> --looks [--only <pattern of clip-metres-light>]      rows of frames of each clip from 3, 10 and 25 m, no server
//   dodges.mjs --profile <dir> --play --server <dir of the server repository> [--off] [--wave 4] [--seconds 150]      a siege with real keys on a private server
// --play aims at the nearest one, holds the right button (the sights) and shoots with the left one. It counts the dodges, rounds and kills.
import { spawn } from 'node:child_process';
import { mkdirSync, openSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { NEW } from './places.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, looks: { type: 'boolean' }, play: { type: 'boolean' }, off: { type: 'boolean' }, server: { type: 'string' }, binary: { type: 'string' }, only: { type: 'string', default: '' }, wave: { type: 'string', default: '4' },
  seconds: { type: 'string', default: '150' }, web: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/dodges') } } });
mkdirSync(o.out, { recursive: true });
const CLIPS = ['DodgeLeft', 'DodgeRight', 'DodgeDuck', 'DodgeLow', 'DodgeFail'], SIZE = [1280, 720], net = 'module("net")', zombies = 'module("zombies")';
const at0 = (z) => `${zombies}.all[${z}]`;
const GRASS = [-23.75, 18.25];
let page, gd;
/** A list or a table of the game. */
const json = async (code) => { const text = await gd(`str(${code})`); try { return JSON.parse(text.replaceAll('<null>', 'null')); } catch { throw new Error(`${code}: ${text.slice(0, 300)}`); } };

/** The pictures of the page with their time, the newest last. */
async function film() {
  const frames = [];
  page.onFrame = (f) => { page.send('Page.screencastFrameAck', { sessionId: f.sessionId }).catch(() => {}); frames.push({ t: f.metadata.timestamp, data: f.data }); if (frames.length > 400) frames.shift(); };
  await page.send('Page.startScreencast', { format: 'jpeg', quality: 88, everyNthFrame: 1 });
  return frames;
}
/** The time of the server for the time 0 of the pictures. */
async function clock() {
  const list = [];
  for (let i = 0; i < 7; i++) { const a = Date.now() / 1000, s = +(await gd(`${net}.server_time()`)), b = Date.now() / 1000; list.push([b - a, s - (a + b) / 2]); }
  return list.sort((x, y) => x[0] - y[0])[0][1];
}
async function row(frames, from, times, file, crop) {
  const files = [];
  for (const [i, t] of times.entries()) {
    const f = frames.reduce((m, x) => (Math.abs(x.t - from - t) < Math.abs(m.t - from - t) ? x : m));
    files.push(join(o.out, `_${i}.jpg`));
    await Bun.write(files.at(-1), Buffer.from(f.data, 'base64'));
  }
  await Bun.$`magick montage ${files} -crop ${crop} +repage -resize 420x -tile ${Math.ceil(files.length / 2)}x -geometry +2+2 -quality 84 ${join(o.out, file)}`.quiet();
}

async function looks() {
  const server = serve(o.web);
  page = await open(NEW.url(server.port), { profile: o.profile, size: SIZE, expected: /Navigation|no server at/ });
  gd = (code) => page.eval(`k16(${JSON.stringify(code)})`);
  // (the page takes `z` of an event only as a float, as JSON gives it)
  const emit = (ev) => gd(`${net}.event.emit(str_to_var(${JSON.stringify(JSON.stringify(ev).replace(/"z":(\d+)/g, '"z":$1.0'))}))`);
  try {
    await page.until(() => NEW.ready(page), 240000);
    await gd(`${net}.playout.arrive(1000.0, Engine.get_singleton("Time").get_ticks_usec() / 1000000.0)`);
    await gd(`${zombies}.horde.load_models()`);
    await page.until(async () => (await gd(`${zombies}.horde.ready_to_draw`)) === 'true', 120000);
    await gd('player.camera.set_cull_mask_value(2, false)');
    await gd('module("hud")._layer.set_visible(false)');
    // the zombies hunt only a player who plays
    await gd(`${net}.set("mode", "play")`);
    await gd(`${net}.set("alive", true)`);
    const id = +(await gd(`${net}.my_id`)), floor = async (x, z) => +(await gd(`world.ray(Vector3(${x},40,${z}),Vector3(${x},-60,${z}),1).position.y`));
    const y = await floor(...GRASS), frames = await film();
    let next = 1;
    for (const [light, hour] of [['day', 12], ['night', 23]]) for (const far of [3, 10, 25]) for (const [c, clip] of CLIPS.entries()) {
      const name = `${clip}-${far}m-${light}`;
      if (!new RegExp(o.only).test(name)) continue;
      await gd(`${zombies}.clear()`);
      await gd(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
      // the eye stands `far` m from the place of the dodge, a little beside the way of the zombie
      const eye = [GRASS[0] + 0.12 * far, GRASS[1] + far + 0.6];
      await gd(`player.place(Vector3(${eye[0]}, ${await floor(...eye)}, ${eye[1]}), ${Math.atan2(eye[0] - GRASS[0], eye[1] - GRASS[1])})`);
      await gd(`player.set("pitch", ${far < 5 ? -0.24 : -0.05})`);
      await gd(`player.camera.set("fov", ${far > 20 ? 24 : far > 5 ? 40 : 72})`);
      const kind = c === 4 ? 0 : c === 3 ? 5 : 1, back = kind ? 6 : 2.5, z = next++;
      await emit({ t: 'zspawn', z: [{ id: z, k: kind, v: c * 3 + (far > 5 ? 1 : 0), p: [GRASS[0], y, GRASS[1] - back], yaw: Math.PI, hp: 100, max: 100, lost: 0, how: 0, own: id }] });
      const at = (what) => gd(`${zombies}.all[${z}].${what}`);
      await page.until(async () => +(await at('position.z')) > GRASS[1] - (kind ? 1.6 : 0.6), 15000).catch(() => {});
      await emit({ t: 'zoffer', z, n: 1, by: id, c: [c], free: false, until: +(await gd(`${net}.server_time()`)) + 1 });
      let from = (await gd(`${zombies}.all[${z}].dodge != null`)) === 'true' ? await json(`[${at0(z)}.dodge.from.x, ${at0(z)}.dodge.from.y, ${at0(z)}.dodge.from.z, ${at0(z)}.dodge.yaw]`) : null;
      if (!from) {
        from = await json(`[${at0(z)}.position.x, ${at0(z)}.position.y, ${at0(z)}.position.z, ${at0(z)}.yaw]`);
        console.log(name, 'NO ROOM', from, await gd(`[${at0(z)}.mode, ${at0(z)}.attack, ${at0(z)}.fall, ${at0(z)}.velocity, ${at0(z)}.body.has("${clip}"), ${zombies}.brain.floor_at(${at0(z)}.position), ${zombies}.brain.free_at(${at0(z)}, ${at0(z)}.position), ${zombies}.dodges._has_room(${zombies}.brain, ${at0(z)}, ${c}, ${at0(z)}.position, ${at0(z)}.yaw), ${net}.ping, 0]`));
        process.exitCode = 1;
      }
      const start = +(await gd(`${net}.server_time()`)) + 0.12;
      await emit({ t: 'zdodge', z, n: 1, c, at: start, p: from.slice(0, 3), yaw: from[3], again: start + 9 });
      await Bun.sleep(1700);
      const zero = start - (await clock()), n = frames.filter((f) => f.t > zero && f.t < zero + 1.2).length;
      await row(frames, zero, [-0.1, 0.1, 0.22, 0.32, 0.42, 0.52, 0.62, 0.75, 0.9, 1.15], `${name}.webp`, '760x640+260+60');
      console.log(name, `${n} pictures`);
    }
  } finally { page.close(); server.stop(true); }
}

async function play() {
  const PORT = 5191, at = '127.0.0.1:8791', log = openSync(join(o.out, 'server.log'), 'w');
  const env = { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: at, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_FRONT: '0', K16_SIEGE_FAST: '1', K16_SIEGE_WAVE: o.wave, ...(o.off && { K16_DODGE: '0' }) };
  const srv = spawn(o.binary ?? join(o.server, 'target/debug/k16-server'), [], { env, cwd: o.server, stdio: ['ignore', log, log] }), web = serve(o.web, { port: PORT });
  try {
    await Bun.sleep(1200);
    page = await open(`http://127.0.0.1:${PORT}/?debug&join=Anna&server=ws://${at}/ws`, { profile: o.profile, size: SIZE });
    gd = (code) => page.eval(`k16(${JSON.stringify(code)})`);
    await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
    await page.until(async () => (await gd(`${net}.mode`)) === 'play' && +(await gd(`${net}.my_id`)) > 0, 90000);
    await page.click();
    await gd('module("weapons").set("always_active", true)');
    const key = async (code, ms = 80) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); };
    const mouse = (type, button) => page.send('Input.dispatchMouseEvent', { type, x: SIZE[0] / 2, y: SIZE[1] / 2, button, clickCount: 1 });
    await key('Digit1');
    await gd('player.camera.set_cull_mask_value(2, false)');      // without the own arms: they hide what it is about
    await gd(`${net}.send({"t":"siege","on":true})`);
    await gd('module("environment").set_env({"hour":12.0,"rate":0.0,"weather":"clear"}, true, false)');
    const frames = await film(), seen = new Set(), tally = { rounds: 0, dodges: {}, shot: 0 };
    let ammo = 0, down = false, sights = false;
    const zero = await clock(), end = Date.now() + 1000 * +o.seconds;
    // one expression: the nearest one that is awake, where its head and its chest are, and all dodges
    const NOW = `[player.position.x, player.position.y, player.position.z, module("weapons").gun_state().get("n", 0), module("weapons").hp, ${zombies}.kills, module("weapons").aimed, ${zombies}.state.st, ${zombies}.state.wave]`;
    while (Date.now() < end) {
      const [px, py, pz, left, hp, kills, , st, wave] = await json(NOW);
      const near = (await json(`${zombies}.stats().near`)).filter((z) => ![5, 6, 7].includes(z[2]));
      const ds = await json(`module("zombies").dodges.now()`);
      for (const d of ds) if (!seen.has(`${d.z} ${d.n}`)) {
        seen.add(`${d.z} ${d.n}`);
        tally.dodges[CLIPS[d.c]] = (tally.dodges[CLIPS[d.c]] ?? 0) + 1;
        const name = `play-${seen.size}-${CLIPS[d.c]}`, from = d.at - zero;
        if (seen.size <= 14) setTimeout(() => row(frames.slice(), from, [-0.1, 0.15, 0.32, 0.45, 0.6, 0.9], `${name}.webp`, '520x347+380+170').catch(() => {}), 1500);
        console.log(((Date.now() - end) / 1000 + +o.seconds).toFixed(1), name, `${Math.hypot(d.p[0] - px, d.p[2] - pz).toFixed(0)} m`);
      }
      if (left < ammo) tally.rounds += ammo - left;
      ammo = left;
      const target = near[0];
      if (target) {
        const p = target[3], head = tally.rounds % 3 === 0, d = Math.hypot(p[0] - px, p[2] - pz), up = p[1] + (head ? 1.5 : 1.15) - py - 1.6;
        await gd(`player.look(wrapf(${Math.atan2(px - p[0], pz - p[2])} - player.yaw, -PI, PI), ${Math.atan2(up, d)} - player.pitch)`);
        if (d < 40 && !sights) { sights = true; await mouse('mousePressed', 'right'); }
        if (d < 32 && !down && Math.random() < 0.35) { down = true; await mouse('mousePressed', 'left'); setTimeout(() => { down = false; mouse('mouseReleased', 'left'); }, 380); }
      } else if (sights) { sights = false; await mouse('mouseReleased', 'right'); }
      Object.assign(tally, { kills, hp, st, wave });
      await Bun.sleep(25);
    }
    await page.shot(join(o.out, 'play-end.png'));
    console.log(JSON.stringify(tally));
    for (const [kind, text] of page.log) if (/ERROR|exception/i.test(`${kind} ${text}`)) console.log(kind, text.slice(0, 300));
    if (!o.off && !seen.size) { console.log('NO DODGE'); process.exitCode = 1; }
  } finally { page?.close(); srv.kill(); web.stop(true); }
}
if (o.looks) await looks();
if (o.play) await play();
process.exit(process.exitCode ?? 0);
