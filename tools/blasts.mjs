#!/usr/bin/env bun
// Blasts and fires must not make a program of the graphics card in the game: each one stops the picture for about 0.1 s. This sets off a grenade, a charge, a shell,
// a Claymore, a rocket, a car, a charge at a wall and the fires, by day and by night, and fails when one of them makes a program or a frame is too long.
// At another time of the day and near a lamp a material is another program, so both hours are needed.
//   blasts.mjs --profile <dir of agent_queue.py> [--hours 13,23]      needs a graphics card and a build with programs.bin; 3 min
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { unpack } from '../web/src/shaderStore.js';
import { open, serve } from './page.mjs';
import { nameOf } from './rare.mjs';

const LONGEST = 50;      // ms of work in one frame
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, hours: { type: 'string', default: '13,23' } } });
const web = join(dirname(dirname(fileURLToPath(import.meta.url))), 'build/web'), nap = Bun.sleep;
// below the queue of the page (web/src/shaders.js): only what the driver gets
const HOOK = `{ const P = WebGL2RenderingContext.prototype, src = new WeakMap(), of = new WeakMap(), { attachShader, shaderSource, linkProgram } = P;
  window.MADE = []; window.LONG = []; window.PHASE = 'load';
  P.shaderSource = function (s, t) { src.set(s, t); shaderSource.call(this, s, t); };
  P.attachShader = function (p, s) { (of.get(p) ?? of.set(p, []).get(p)).push(src.get(s) ?? ''); attachShader.call(this, p, s); };
  P.linkProgram = function (p) { if (PHASE !== 'load') MADE.push([PHASE, of.get(p)]); linkProgram.call(this, p); };
  const raf = window.requestAnimationFrame.bind(window);
  window.requestAnimationFrame = (f) => raf((t) => { const a = performance.now(); f(t); if (PHASE !== 'load') LONG.push([PHASE, Math.round(performance.now() - a)]); }); }`;
const known = new Map((await unpack(new Blob([readFileSync(join(web, 'programs.bin'))]).stream())).map((p) => [nameOf(p), p[3] ? 'rare' : 'in programs.bin']));
const server = serve(web), page = await open(`http://127.0.0.1:${server.port}/?debug&look=0&server=ws://127.0.0.1:9`, { profile: o.profile, size: [1280, 720], flags: ['--mute-audio'], expected: /net: |no server at/, before: HOOK });
const ask = async (c) => JSON.parse(await page.eval(`(kalkune.debug(${JSON.stringify(JSON.stringify(c))}), kalkune.answer)`)), gd = async (code) => (await ask({ run: code })).value;
const emit = (ev) => gd(`module("net").event.emit(${JSON.stringify(ev)})`), floor = async (x, z) => +(await gd(`ray(Vector3(${x}, 40, ${z}), Vector3(${x}, -60, ${z})).position.y`)) || 0;
let id = 70000, bad = 0;
try {
  await page.until(() => page.log.some(([, t]) => /^load: play/.test(t)), 240000);
  await nap(20000);
  const cars = []; for (let c = 0; c < +(await gd('module("vehicles").list.size()')); c++) if ((await gd(`module("vehicles").kind(${c})`)) === '0') cars.push(c);
  for (const hour of o.hours.split(',').map(Number)) {
    await page.eval(`(PHASE = 'light ${hour}', 0)`);
    await gd(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
    const x = hour === 13 ? 14 : 10, z = hour === 13 ? -30 : -44, y = await floor(x, z - 8); await ask({ place: [x, y + 0.1, z, 0, -0.1] }); await nap(4000);
    const step = async (name, f, ms = 2500) => { await page.eval(`(PHASE = ${JSON.stringify(`${hour} h ${name}`)}, 0)`); await f(); await nap(ms); };
    const zed = (n) => emit({ t: 'zspawn', z: Array.from({ length: n }, (_, k) => ({ id: id++, k: k % 3, v: 23 * k, p: [x - 3 + 1.5 * k, y, z - 9], yaw: 3.1, hp: 100, max: 100, lost: 0, how: 0, own: 99 })) });
    await step('nothing', async () => {}); await step('zombies', () => zed(5));
    await step('grenade', () => emit({ t: 'gblast', id: id++, by: 77, k: 0, p: [x, y + 0.1, z - 7] }));
    await step('dead by it', async () => { for (let i = 0; i < 3; i++) await emit({ t: 'zdie', z: id - 6 + i, by: 99, w: 1, part: i, p: [0, 1, -3], gib: i === 1 }); });
    await step('12 torn apart at 2 m', async () => { const a = id; await emit({ t: 'zspawn', z: Array.from({ length: 12 }, (_, k) => ({ id: id++, k: [0, 1, 2, 3, 4, 5, 6, 7, 9, 0, 1, 2][k], v: 23 * k, p: [x - 3 + 0.5 * k, y, z - 2 - (k % 3)], yaw: 3.1, hp: 100, max: 100, lost: [0, 1, 2, 4, 8, 16][k % 6], how: 0, own: 99 })) }); await nap(1500); await emit({ t: 'gblast', id: id++, by: 77, k: 0, p: [x, y + 0.1, z - 3] }); for (let i = 0; i < 12; i++) await emit({ t: 'zdie', z: a + i, by: 99, w: 7, part: i % 6, p: [0, 3, -3], gib: i % 3 !== 2 }); }, 5000);
    await step('charge on the ground', () => emit({ t: 'blast', id: id++, p: [x + 4, y, z - 9], hole: 0, crater: 2 }));
    await step('shell', () => emit({ t: 'shell', id: id++, n: 0, p: [x - 5, y, z - 12], hole: 0, crater: 2.4, by: 77 }));
    await step('Claymore', async () => { await emit({ t: 'mine', id: 5, by: 77, p: [x + 1, y, z - 6], yaw: 0, a: 0 }); await nap(600); await emit({ t: 'mineblast', id: 5, by: 77, p: [x + 1, y, z - 6], yaw: 0 }); });
    await step('rocket at the ground', async () => { await emit({ t: 'rocket', rid: 900 + hour, by: 77, o: [x, y + 1.5, z], d: [0, -0.1, -1] }); await nap(300); await emit({ t: 'boom', rid: 900 + hour, p: [x + 2, y, z - 10], hole: 0, crater: 1.2 }); });
    const c = cars[hour === 13 ? 0 : 1], at = String(await gd(`module("vehicles").list[${c}].position`)).match(/-?[\d.]+/g).map(Number); await step('at a car', () => ask({ place: [at[0] + 7, at[1] + 0.6, at[2] + 3, 1.2, -0.05] }));
    await step('car on fire', () => emit({ t: 'cfire', c, on: true })); await step('car explodes', () => emit({ t: 'cboom', c, p: at, by: 77 }));
    // a wall of house 16
    const wall = await gd(`ray(Vector3(${x}, ${y + 1.4}, ${z}), Vector3(${x - 80}, ${y + 1.4}, ${z}))`), w = String(wall).match(/position": \(([^)]*)\)/)?.[1].split(',').map(Number) ?? [x - 20, y + 1.4, z]; await step('at a wall', () => ask({ place: [w[0] + 8, y + 0.1, w[2], Math.PI / 2, 0] }));
    await step('charge at a wall', () => emit({ t: 'blast', id: id++, p: [w[0] + 0.1, w[1], w[2]], hole: 1.5, crater: 0 }), 5000);
    await step('back', () => ask({ place: [x, y + 0.1, z, 0, 0] }));
    await step('fire on the ground', () => gd(`module("fire").take(${JSON.stringify({ t: 'burn', p: Array.from({ length: 6 }, (_, i) => [8000 + 100 * hour + i, x - 3 + i, y, z - 6, 60]) })})`));
    const near = `module("plants").trees.near(${x}, ${z - 12}, 60.0)`, trees = []; for (let i = 0; i < Math.min(2, +(await gd(`${near}.size()`))); i++) trees.push(+(await gd(`${near}[${i}].id`)));
    await step(`${trees.length} trees burn`, () => gd(`module("fire").take(${JSON.stringify({ t: 'burn', r: trees.map((t) => [t, 60]) })})`));
    await step('a wall burns', () => gd(`module("fire").take(${JSON.stringify({ t: 'burn', w: [[8100 + hour, w[0] + 0.05, w[1], w[2], 0, 60, 0]] })})`));
    await step('a burning zombie', async () => { const a = id; await zed(2); await nap(400); await gd(`module("fire").take(${JSON.stringify({ t: 'burn', z: [[a, 60, -1]] })})`); });
    await step('flamethrower', async () => { await gd('module("fire").valve(true, false)'); for (let i = 0; i < 12; i++) { await gd(`module("fire").aim(Vector3(${x}, ${y + 1.4}, ${z - 1}), Vector3(-0.2, 0, -1).normalized(), 0.0)`); await nap(80); } await gd('module("fire").valve(false, false)'); });
  }
  const made = JSON.parse(await page.eval('JSON.stringify(MADE)')), long = JSON.parse(await page.eval('JSON.stringify(LONG)'));
  for (const p of new Set(long.map((l) => l[0]))) {
    const most = Math.max(...long.filter((l) => l[0] === p).map((l) => l[1])), own = made.filter((m) => m[0] === p), slow = most > LONGEST && !p.startsWith('light');
    console.log(`${p}: ${own.length} programs, the longest frame ${most} ms${slow ? ' TOO LONG' : ''}`);
    for (const [, texts] of own) console.log(`   [${known.get(nameOf(texts)) ?? 'not in programs.bin'}] ${nameOf(texts)}`);
    bad += own.length + slow;
  }
  bad += page.faults.length;
  console.log(bad ? `${bad} faults ${page.faults.slice(0, 3).join('; ')}` : 'no program after the start of the game, no long frame');
} finally {
  await Promise.race([page.quit(), nap(9000)]).catch(() => {});
  server.stop(true);
}
process.exit(bad ? 1 : 0);
