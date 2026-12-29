#!/usr/bin/env bun
// The dead on a car and on the BTR in the web build, without a server: pictures of each climb, of the blows and of each fall (#224).
//   riders.mjs --profile <dir of agent_queue.py> --out <dir> [--only <a pattern of the name>]
// It sends the page the events `mount` of the server: LOOK at the hands and the knees on the plates.
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { NEW } from './places.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string', default: join(ROOT, 'build/riders') }, web: { type: 'string', default: join(ROOT, 'build/web') }, only: { type: 'string', default: '' } } });
mkdirSync(o.out, { recursive: true });
const data = await Bun.file(join(ROOT, 'game/zombies/car_clips.json')).json();
const SHOTS = 8, HOW = ['left', 'right', 'back', 'front', 'thrown', 'shot'];
const SCENES = Object.entries(data.climbs).map(([name, c]) => ({ name, kind: c.vehicle, slot: c.slot, f: Object.values(data.climbs).filter((x) => x.vehicle === c.vehicle && x.slot === c.slot).indexOf(c), low: typeof c.start === 'number' ? c.start : -1, s: c.s, climb: true }));
for (const [kind, slot] of [[0, 0], [1, 2]]) SCENES.push({ name: `beat-${kind}-${slot}`, kind, slot, s: 3.5, up: true });
for (const [kind, slot, how] of [[0, 0, 0], [0, 1, 2], [0, 3, 4], [1, 3, 1]]) SCENES.push({ name: `fall-${kind}-${slot}-${HOW[how]}`, kind, slot, s: 1.6, how });

const server = serve(o.web), page = await open(NEW.url(server.port), { profile: o.profile, size: [1280, 720], expected: /Navigation|no server at/ });
const gd = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const net = 'module("net")', zombies = 'module("zombies")', cars = 'module("vehicles")';
const now = async () => +(await gd(`${net}.server_time()`));
const emit = (ev) => gd(`${net}.event.emit(str_to_var(${JSON.stringify(JSON.stringify(ev).replace(/"z":(\d+)/, '"z":$1.0'))}))`);      // the net gives floats
const vec = async (code) => { const out = await gd(code); return (String(out).match(/-?[\d.]+(?:e-?\d+)?/g) ?? (() => { throw new Error(`${code}: ${out}`); })()).map(Number); };
let next = 1;

/** The vehicle number `c` of the page and the eye beside the place of the scene. */
async function look(c, s) {
  const slot = data.slots[s.kind][s.slot], at = slot.at ?? [0, 2.2, -0.6];
  const side = s.climb && s.name.endsWith('R') && s.name !== 'CarRoofR' ? 1 : -1;
  const eye = [at[0] + side * 2.9, at[2] - (s.name.includes('Rear') || s.slot === 1 || s.slot === 4 ? -1.9 : 1.9)];
  const [x, y, z] = await vec(`${cars}.list[${c}].transform * Vector3(${eye[0]}, 0.9, ${eye[1]})`), [tx, ty, tz] = await vec(`${cars}.list[${c}].transform * Vector3(${at[0]}, ${at[1] + 0.35}, ${at[2]})`);
  await gd(`player.place(Vector3(${x}, ${y - 0.6}, ${z}), ${Math.atan2(x - tx, z - tz)})`);
  await gd(`player.set("pitch", ${Math.atan2(ty - y - 1.0, Math.hypot(tx - x, tz - z))})`);
}

async function scene(s) {
  await gd(`${zombies}.clear()`);
  let c = 0;
  while ((await vec(`${cars}.list[${c}].kind.id`))[0] !== s.kind) c++;
  await look(c, s);
  await Bun.sleep(900);
  const id = next++, climb = data.climbs[s.name];
  const from = s.climb && s.low < 0 ? [climb.start[0], 0, climb.start[1]] : [0, 0, -5];
  const p = await vec(`${cars}.list[${c}].transform * Vector3(${from})`), yaw = +(await gd(`${cars}.list[${c}].rotation.y`)) + (climb && s.low < 0 ? climb.start[2] * Math.PI / 180 : 0);
  await emit({ t: 'zspawn', z: [{ id, k: 0, v: (id * 37) % 256, p, yaw, hp: 100, max: 100, lost: 0, how: 4, own: 0 }] });
  const row = { t: 'mount', z: id, c, s: s.slot, f: s.f ?? 0 };
  await emit({ ...row, s: s.low >= 0 ? s.low : s.slot, st: s.climb && s.low < 0 ? 0 : 1, at: (await now()) + (s.climb && s.low < 0 ? 0.6 : 0) });
  await Bun.sleep(500);
  const at = (await now()) + 0.15;
  if (s.climb) await emit({ ...row, st: 0, at });
  else if (s.up) await emit({ ...row, st: 1, at });
  else {
    const e = data.slots[s.kind][s.slot], off = { 0: [-1.7, e.at[2]], 1: [2.4, e.at[2]], 2: [e.at[0], 3.2], 4: [-2.6, 1.5] }[s.how];
    await emit({ ...row, st: 2, how: s.how, at, p: await vec(`${cars}.list[${c}].transform * Vector3(${off[0]}, 0, ${off[1]})`) });
  }
  const files = [];
  for (let i = 0; i < SHOTS; i++) {
    while ((await now()) < at + s.s * i / (SHOTS - 1)) await Bun.sleep(4);
    files.push(join(o.out, `_${i}.png`));
    await page.shot(files[i]);
  }
  await Bun.$`magick montage ${files} -crop 760x600+260+60 +repage -resize 480x -tile 4x -geometry +2+2 -quality 84 ${join(o.out, `${s.name}.webp`)}`;
  console.log(s.name, await gd(`${zombies}.all[${id}].held`));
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
