#!/usr/bin/env bun
// Frame times of the game without a page (the app) at the places of speed.mjs: the editor of Godot runs the checkout in a window.
//   app_speed.mjs [--runs 3] [--only "yard noon"] [--compare ao] [--shots <dir>] [--fresh] [--walk 300] [--method forward_plus] [--display wayland] [--godot <program>] [--size 1280x720]
// --compare: a part that is switched off in turn at each place (`COMPARE`). --fresh: the first start, without the shader caches of the engine and of the driver
// (on a Mac the driver keeps its own: there only the very first start of the app is one).
// --walk: seconds of a walk through all places before the measurement; the answer has each frame over 33 ms.
// The window must not be covered, and nothing waits for the display (--disable-vsync). Needs `tools/models.mjs pull` and `native`.
import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { PLACES } from './places.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
/** What a variant changes (game/tests/app_speed.gd). */
export const COMPARE = {
  ao: [{ name: 'app' }, { name: 'no ambient occlusion', graphics: { ao: false } }],
  occlusion: [{ name: 'app' }, { name: 'all drawn', occlusion: false }],
  ssr: [{ name: 'app' }, { name: 'puddle reflections', graphics: { ssr: true } }],
  same: [{ name: 'app' }, { name: 'app again' }],      // how much two measurements and two pictures of the same things differ (the wind moves the leaves)
};
const { values: o } = parseArgs({ options: { runs: { type: 'string', default: '3' }, only: { type: 'string', multiple: true, default: [] }, compare: { type: 'string' }, shots: { type: 'string' },
  fresh: { type: 'boolean' }, walk: { type: 'string' }, method: { type: 'string' }, display: { type: 'string' }, godot: { type: 'string', default: 'godot' }, size: { type: 'string', default: '1280x720' }, frames: { type: 'string', default: '250' } } });
if (o.compare && !COMPARE[o.compare]) throw new Error(`--compare: one of ${Object.keys(COMPARE)}`);
const dir = mkdtempSync(join(tmpdir(), 'k16-speed-')), job = join(dir, 'job.json'), out = join(dir, 'answer.json');
const places = Object.fromEntries(Object.entries(PLACES).filter(([n]) => !o.only.length || o.only.includes(n)));
if (o.shots) mkdirSync(o.shots, { recursive: true });
await Bun.write(job, JSON.stringify({ places, runs: +o.runs, frames: +o.frames, variants: COMPARE[o.compare] ?? [{ name: 'app' }], ...(o.shots && { shots: resolve(o.shots) }), ...(o.walk && { walk: +o.walk }) }));
// the options and the profile of a player of the app do not count: the tool has its own directory (build/speed), with the shader cache of the engine
// and that of the driver (NVIDIA and Mesa; a Mac keeps the cache of its driver where no program can move it). --fresh: both are empty, as at the
// first start of the app; the run after it is a second start.
const home = join(ROOT, 'build/speed');
if (o.fresh) rmSync(home, { recursive: true, force: true });
mkdirSync(join(home, 'driver'), { recursive: true });
const env = { ...process.env, XDG_DATA_HOME: home, __GL_SHADER_DISK_CACHE_PATH: join(home, 'driver'), MESA_SHADER_CACHE_DIR: join(home, 'driver') };
const args = ['--path', join(ROOT, 'game'), '--disable-vsync', '--resolution', o.size, ...(o.method ? ['--rendering-method', o.method] : []), ...(o.display ? ['--display-driver', o.display] : []), '--script', 'res://tests/app_speed.gd', '--', job, out];
const child = Bun.spawn([o.godot, ...args], { env, stdout: 'pipe', stderr: 'pipe' });
const BAD = /^\s*(SCRIPT ERROR:|ERROR:|WARNING:|USER ERROR:|USER WARNING:)/, faults = new Map();
async function read(stream) {
  let rest = '';
  for await (const chunk of stream.pipeThrough(new TextDecoderStream())) {
    const lines = (rest + chunk).split('\n');
    rest = lines.pop();
    for (const line of lines) {
      if (/^(speed|site|load):/.test(line)) console.log(line);
      if (BAD.test(line)) faults.set(line.trim().slice(0, 200), (faults.get(line.trim().slice(0, 200)) ?? 0) + 1);
    }
  }
}
await Promise.all([read(child.stdout), read(child.stderr), child.exited]);
const file = Bun.file(out);
if (!await file.exists()) { for (const [text, n] of faults) console.log(`${n} x ${text}`); rmSync(dir, { recursive: true, force: true }); throw new Error('the game gave no answer'); }
const a = await file.json();
rmSync(dir, { recursive: true, force: true });
console.log(`${a.card}, ${a.api}, ${a.method}, ${a.display}, window ${a.window.join(' x ')}, picture ${a.picture.join(' x ')}, ready after ${a.ready_s.toFixed(1)} s`);
console.log('median/p95 in ms of each run; then the ms of the card, the draw calls and the triangles of the last run');
for (const place of Object.keys(places)) {
  for (const { name } of COMPARE[o.compare] ?? [{ name: 'app' }]) {
    const runs = a.rows[place]?.[name];
    if (!runs) continue;
    const last = runs.at(-1);
    console.log(place.padEnd(20), name.padEnd(22), runs.map((r) => `${r.median.toFixed(2)}/${r.p95.toFixed(2)}`).join('  '), ` card ${last.gpu.toFixed(2)}  ${last.calls} calls  ${last.triangles} triangles`);
  }
}
console.log(`memory of the card: ${a.video_mb.toFixed(0)} MB, ${a.texture_mb.toFixed(0)} MB of it textures`);
console.log('the longest frame in ms:', Object.entries(a.longest).map(([k, v]) => `${k} ${v.toFixed(0)}`).join(', '));
const loading = a.long.filter(([, , what]) => what === 'load').sort((x, y) => y[1] - x[1]);
console.log(`the loading: ${loading.length} frames over 33 ms, ${loading.filter(([, ms]) => ms > 1000).length} over 1 s; the longest: ${loading.slice(0, 8).map(([s, ms]) => `${ms.toFixed(0)} ms at ${s.toFixed(0)} s`).join(', ')}`);
const late = a.long.filter(([, , what]) => what.startsWith('walk'));
if (o.walk) console.log(`the walk: ${late.length} frames over 33 ms; the longest: ${late.sort((x, y) => y[1] - x[1]).slice(0, 12).map(([s, ms, what]) => `${ms.toFixed(0)} ms at ${s.toFixed(0)} s (${what})`).join(', ')}`);
for (const [text, n] of faults) console.log(`${n} x ${text}`);
