#!/usr/bin/env bun
// The Brute at a car and at the BTR in the web build, without a server: pictures of the blow, the two lifts and the two blows on the gun (#233).
//   heaves.mjs --profile <dir of agent_queue.py> --out <dir> [--only <a pattern of the name>]
// It sends the page the events `heave`, `shove` and `gun` of the server: LOOK at the hands on the sill while the vehicle turns.
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { NEW } from './places.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string', default: join(ROOT, 'build/heaves') }, web: { type: 'string', default: join(ROOT, 'build/web') }, only: { type: 'string', default: '' } } });
mkdirSync(o.out, { recursive: true });
const data = await Bun.file(join(ROOT, 'game/zombies/brute_clips.json')).json();
const SHOTS = 8, SWING = 0, LIFT = 1, GUN = 2, DEG = Math.PI / 180;
const SCENES = [
  { name: 'car-swing-left', kind: 0, side: -1, does: SWING, clip: 'BruteSwing', more: 1 }, { name: 'car-lift-right', kind: 0, side: 1, does: LIFT, clip: 'BruteLift', more: 0.6 },
  { name: 'btr-gun-side', kind: 1, side: -1, does: GUN, clip: 'BruteGun', gun: 80 }, { name: 'btr-gun-ahead', kind: 1, side: -1, does: GUN, f: 1, clip: 'BruteGunUp', gun: 0 },
  { name: 'btr-heave-left', kind: 1, side: -1, does: LIFT, clip: 'BruteHeave', more: 1.5, gun: 0 }];

const server = serve(o.web), page = await open(NEW.url(server.port), { profile: o.profile, size: [1280, 720], expected: /Navigation|no server at/ });
const gd = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const net = 'module("net")', zombies = 'module("zombies")', cars = 'module("vehicles")';
const now = async () => +(await gd(`${net}.server_time()`));
const emit = (ev) => gd(`${net}.event.emit(str_to_var(${JSON.stringify(JSON.stringify(ev).replace(/"z":(\d+)/, '"z":$1.0'))}))`);      // the net gives floats
const vec = async (code) => { const out = await gd(code); return (String(out).match(/-?[\d.]+(?:e-?\d+)?/g) ?? (() => { throw new Error(`${code}: ${out}`); })()).map(Number); };
let next = 1;

async function scene(s) {
  await gd(`${zombies}.clear()`);
  let c = 0;
  while ((await vec(`${cars}.list[${c}].kind.id`))[0] !== s.kind) c++;
  const car = `${cars}.list[${c}]`, row = data[s.clip], big = s.does === GUN ? 4.7 : s.kind ? 6.5 : 4.2;
  await gd(`${car}.respawn()`);
  if (s.gun !== undefined) await gd(`${car}.set("turret_yaw", ${s.gun * DEG})`);
  await Bun.sleep(1500);
  const [x, y, z] = await vec(`${car}.transform * Vector3(${s.does === GUN ? s.side * 5.2 : s.side * big * 0.6}, 0, ${s.does === GUN ? -5.4 : -big})`), [tx, ty, tz] = await vec(`${car}.transform * Vector3(${s.side * 0.9}, ${s.does === GUN ? 1.7 : 1.2}, ${s.kind ? -1.8 : 0})`);
  await gd(`player.place(Vector3(${x}, ${y + 0.1}, ${z}), ${Math.atan2(x - tx, z - tz)})`);
  await gd(`player.set("pitch", ${Math.atan2(ty - y - 1.6, Math.hypot(tx - x, tz - z))})`);
  await Bun.sleep(900);
  const a = s.gun * DEG, far = row.start.gun?.[0], left = Array.isArray(row.start) ? row.start : [-Math.sin(a) * far, -1.02 - Math.cos(a) * far, 0];
  const start = Array.isArray(row.start) ? [-s.side * left[0], left[1]] : left;
  const p = await vec(`${car}.transform * Vector3(${start[0]}, 0, ${start[1]})`), mid = await vec(`${car}.position`), yaw = Math.atan2(p[0] - mid[0], p[2] - mid[2]);
  const id = next++;
  await emit({ t: 'zspawn', z: [{ id, k: 7, v: 3, p, yaw, hp: 900, max: 900, lost: 0, how: 4, own: 0 }] });
  await Bun.sleep(1200);
  const at = (await now()) + 0.15, ev = { t: 'heave', z: id, c, do: s.does, side: s.side, f: s.f ?? 0, at };
  await emit({ ...ev, st: 0 });
  const end = row.s + (s.more ?? 0), files = [];
  let hit = row.hit ?? row.hands[1];
  const strike = async () => {
    if (!hit || (await now()) < at + hit) return;
    hit = 0;
    await emit({ ...ev, st: 2 });
    if (s.does === GUN) await emit({ t: 'gun', c, broken: true });
    if (s.does === SWING) await emit({ t: 'shove', c, v: await vec(`${car}.basis * Vector3(${-s.side * 5.5}, 3.2, 0)`), w: await vec(`${car}.basis * Vector3(0, 0, ${s.side * 3})`) });
  };
  for (let i = 0; i < SHOTS; i++) {
    do await strike(); while ((await now()) < at + end * i / (SHOTS - 1));
    files.push(join(o.out, `_${String(i).padStart(2, '0')}.png`));
    await page.shot(files[i]);
  }
  await Bun.$`magick montage ${files} -crop 900x600+190+60 +repage -resize 480x -tile 4x -geometry +2+2 -quality 84 ${join(o.out, `${s.name}.webp`)}`;
  if (s.does === GUN) {                      // the bent barrels from near
    await gd(`${zombies}.clear()`);
    const [x, y, z] = await vec(`${car}.transform * Vector3(${s.side * 3.4}, 0, -3.6)`), [tx, ty, tz] = await vec(`${car}.transform * Vector3(${s.gun ? s.side * 1.2 : 0}, 1.9, ${s.gun ? -1.2 : -2.0})`);
    await gd(`player.place(Vector3(${x}, ${y + 0.6}, ${z}), ${Math.atan2(x - tx, z - tz)})`);
    await gd(`player.set("pitch", ${Math.atan2(ty - y - 2.0, Math.hypot(tx - x, tz - z))})`);
    await Bun.sleep(400);
    await page.shot(join(o.out, '_after.png'));
    await Bun.$`magick ${join(o.out, '_after.png')} -crop 900x600+190+60 +repage -quality 84 ${join(o.out, `${s.name}-after.webp`)}`;
  }
  console.log(s.name, 'up', (await vec(`${car}.basis.y.y`))[0].toFixed(2), 'barrel', await gd(`${car}.turret_yaw`), 'broken', await gd(`${car}.gun_broken`));
}

try {
  await page.until(() => NEW.ready(page), 240000);
  await gd(`${net}.playout.arrive(1000.0, Engine.get_singleton("Time").get_ticks_usec() / 1000000.0)`);
  await gd(`${zombies}.horde.load_models()`);
  await page.until(async () => (await gd(`${zombies}.horde.ready_to_draw`)) === 'true', 120000);
  await gd(`${net}.set("my_id", 0)`);
  await gd('module("weapons").set("always_active", true)');      // no mouse is in this browser
  await gd('player.camera.set_cull_mask_value(2, false)');
  await gd(`module("environment").set_env({"hour":12.0,"rate":0.0,"weather":"clear"}, true, false)`);
  for (const s of SCENES.filter((s) => new RegExp(o.only).test(s.name))) await scene(s);
  for (const [kind, text] of page.log) if (/ERROR|exception/i.test(`${kind} ${text}`)) console.log(kind, text.slice(0, 300));
} finally {
  page.close();
  server.stop(true);
}
