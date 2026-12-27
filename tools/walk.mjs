#!/usr/bin/env bun
// A bot plays a block of houses or a junction, in Godot without a window: the physics and the player of the game.
//   walk.mjs <plan.json> <out.json>
//   plan: { ids: [house] to play inside, open: [house] only a way from the road to a door, road: [[x, z]] to run along,
//           roads: { house: [x, z] } a start on the road, plant: [fault] for a test of the bot (game/tests/walk/plant.gd) }
//   out:  { faults: [{ kind, text, item: house | null, at: [x, y, z] }], done: [text], track: [[x, z]] }
// The tiles come as in tiles.mjs (TILES=<directory>). It needs what `tools/models.mjs native` makes from models/.
// The end is 0 when the bot went through the plan (the faults are data), else 1 with the cause.
import { existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { write } from './tiles.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const ROUND_ROAD = 80, ROUND_HOUSE = 30;      // m: the search goes 75 m from its start
const WAIT = 20 * 60;                         // s

const json = (path) => JSON.parse(readFileSync(path, 'utf8'));

/** The tiles that the bot can meet, and the names of all packs of the run. */
export function packs(plan, meta, catalog) {
  const T = meta.tiles, built = new Set(T.built.map((t) => t.join())), keys = new Set(), houses = {};
  const round = (x, z, r) => {
    for (let i = Math.floor((x - r - T.x0) / T.size); i <= Math.floor((x + r - T.x0) / T.size); i++) {
      for (let j = Math.floor((z - r - T.z0) / T.size); j <= Math.floor((z + r - T.z0) / T.size); j++) if (built.has(`${i},${j}`)) keys.add(`${i},${j}`);
    }
  };
  const of = new Map(meta.houses.map((h) => [h.i, h]));
  for (const p of plan.road ?? []) round(...p, ROUND_ROAD);
  for (const id of new Set([...(plan.ids ?? []), ...(plan.open ?? [])])) {
    const h = of.get(id), from = plan.roads?.[id];
    if (!h) throw new Error(`no house ${id} in models/town_meta.json`);
    if (!catalog.houses[id]) throw new Error(`house ${id} is not in models/detail.json`);
    if (!from && !plan.ids?.includes(id)) throw new Error(`house ${id} of \`open\` has no point in \`roads\``);
    houses[id] = [...h.c, h.r];
    round(...h.c, h.r + ROUND_HOUSE);
    if (from) round(...from, ROUND_ROAD);
  }
  const chunks = Object.keys(catalog.chunks).filter((n) => plan.ids?.includes(+n.split('_')[1])).map((n) => `chunk/${n.slice(2)}`);
  return { houses, tiles: [...keys], names: ['parts', 'site', ...[...keys].map((k) => `tile/${k.replace(',', '_')}`), ...chunks] };
}

/** Plays the plan and gives {faults, done, track}. */
export async function walk(plan) {
  for (const n of ['town_meta.json', 'detail.json', 'water.json']) {
    if (!existsSync(join(ROOT, 'build/raw', n)) || !readFileSync(join(ROOT, 'build/raw', n)).equals(readFileSync(join(ROOT, 'models', n)))) throw new Error(`build/raw/${n} is not that of models/: tools/models.mjs native`);
  }
  if (!existsSync(join(ROOT, 'game/.godot/global_script_class_cache.cfg'))) await godot(['--import'], 300);
  mkdirSync(join(ROOT, 'build'), { recursive: true });
  const dir = mkdtempSync(join(ROOT, 'build/walk-'));
  const killed = () => { game?.kill('SIGKILL'); rmSync(dir, { recursive: true, force: true }); process.exit(1); };
  for (const s of ['SIGTERM', 'SIGINT', 'SIGHUP']) process.once(s, killed);
  try {
    const { names, tiles, houses } = packs(plan, json(join(ROOT, 'models/town_meta.json')), json(join(ROOT, 'models/detail.json')));
    await write(names, dir);
    const job = join(dir, 'job.json'), out = join(dir, 'out.json');
    writeFileSync(job, JSON.stringify({ plan, dir, tiles, houses }));
    const log = await godot(['--fixed-fps', '60', '--script', 'res://tests/walk.gd', '--', job, out], WAIT);
    if (!existsSync(out)) throw new Error(`Godot gave no answer\n${log.slice(-3000)}`);
    if (process.env.WALK_LOG) console.log(log);
    return json(out);
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

let game = null;
const BROKEN = /^\s*(SCRIPT ERROR|Parse Error|ERROR):/m, AT_EXIT = /still in use at exit|leaked at exit/;

/** Runs Godot and gives what it wrote. It goes on after an error of a script, and then a walk proves nothing: the first one stops it. */
async function godot(args, seconds) {
  const run = game = Bun.spawn(['godot', '--headless', '--path', join(ROOT, 'game'), ...args], { stdout: 'pipe', stderr: 'pipe' });
  let log = '', cause = '';
  const stop = (why) => { cause ||= why; run.kill('SIGKILL'); };
  const clock = setTimeout(() => stop(`no end after ${seconds} s`), seconds * 1000);
  const read = async (from) => {
    const text = new TextDecoder();
    let line = '';
    for await (const part of from) {
      const lines = (line + text.decode(part, { stream: true })).split('\n');
      line = lines.pop();
      for (const l of lines) { log += `${l}\n`; if (BROKEN.test(l) && !AT_EXIT.test(l)) setTimeout(() => stop(l.trim()), 200); }
    }
  };
  await Promise.all([read(run.stdout), read(run.stderr)]);
  const code = await run.exited;
  clearTimeout(clock);
  if (cause || code) throw new Error(`Godot: ${cause || `ended with ${code}`}\n${log.slice(-3000)}`);
  return log;
}

if (import.meta.main) {
  const [plan, out] = process.argv.slice(2);
  if (!plan || !out) { console.error('walk.mjs <plan.json> <out.json>'); process.exit(2); }
  try {
    const answer = await walk(json(plan)), to = resolve(out);
    writeFileSync(`${to}.part`, JSON.stringify(answer, null, 1));
    renameSync(`${to}.part`, to);
    console.log(`${answer.faults.length} faults; ${answer.done.join('; ')}`);
  } catch (e) { console.error(e.message ?? e); process.exit(1); }
}
