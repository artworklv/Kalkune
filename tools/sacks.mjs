#!/usr/bin/env bun
// Pictures of the sacks in the web build, in the light of the game: LOOK at them. It also counts the textures of each program with the
// limits of a Mac (card.mjs) and looks for sacks that flicker.
//   sacks.mjs --profile <dir of agent_queue.py> [--out build/sacks] [--root <web build>] [--only noon,rain]
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { MAC } from './card.mjs';
import { open, serve } from './page.mjs';
import { apart, fields, refused } from './picture.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string', default: join(ROOT, 'build/sacks') }, root: { type: 'string', default: join(ROOT, 'build/web') }, only: { type: 'string' } } });
const SKIES = { noon: [12, 'clear'], night: [21, 'clear'], rain: [14.5, 'rain'], fog: [9, 'fog'] };
// what stands there, its level, its front (1) or its back (0) to the eye, the place of the eye (m to the side, m away), pitch
const VIEWS = { wall: ['wall', 0, 1, 0.6, 3.0, -0.28], close: ['wall', 0, 1, 0.3, 1.3, -0.45], back: ['wall', 0, 0, -0.6, 2.6, -0.28], sacks: ['sacks', 0, 1, 0, 2.4, -0.55], sacks1: ['sacks', 1, 1, 0, 2.4, -0.55],
  far0: ['wall', 0, 1, 0, 12, -0.07], far1: ['wall', 1, 1, 0, 12, -0.07], pieces: ['pieces', 0, 1, 0, 13, -0.12], away: ['pieces', 0, 1, 0, 40, -0.03],
  ...Object.fromEntries(['straight', 'corner', 'low', 'embrasure'].flatMap((k) => [[k, [k, 0, 1, 0, 6, -0.2]], [`${k}-40`, [k, 0, 1, 0, 40, -0.03]]])) };
const AT = [-88, -32];                     // the open meadow west of house 20, x and z; the eye stands north of it, with the sun behind it
mkdirSync(o.out, { recursive: true });
const server = serve(o.root), page = await open('about:blank', { profile: o.profile, size: [1920, 1080], before: MAC });
const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
async function run(code) {
  const answer = await ask(code);
  if (answer !== '<null>' && answer !== 'true') throw new Error(`${code}: ${answer}`);
}
const DEMO = 'get_node("Sacks")';
let bad = 0;
try {
  await page.send('Page.navigate', { url: `http://127.0.0.1:${server.port}/?debug&server=ws://127.0.0.1:9` });
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  const ground = Number(await ask(`module("territory").ground(${AT})`));
  if (!Number.isFinite(ground)) throw new Error('no ground there');
  await run('add_child(Engine.get_singleton("ResourceLoader").load("res://tests/sack_wall.gd").new())');
  await run('get_child(get_child_count() - 1).set("name", "Sacks")');
  // the sun is behind the eye: without this the soft shadow of the own player lies on the sacks
  await page.until(async () => /Node3D/.test(await ask('module("players")._shadow')), 20000);
  await run('module("players").set("process_mode", 4)');
  await run('module("players")._shadow.set("visible", false)');
  for (const [sky, [hour, weather]] of Object.entries(SKIES)) {
    if (o.only && !o.only.split(',').includes(sky)) continue;
    await run(`module("environment").set_env({"hour":${hour.toFixed(2)},"rate":0.0,"weather":"${weather}"}, true, false)`);
    for (const [name, [what, level, front, side, away, pitch]] of Object.entries(VIEWS)) {
      await ask(`${DEMO}.show_at(self, "${what}", Vector3(${AT[0]}, ${ground}, ${AT[1]}), ${front ? '0.0' : Math.PI}, ${level})`);
      const feet = Number(await ask(`module("territory").ground(${AT[0] - side}, ${AT[1] - away})`));
      await run(`player.place(Vector3(${AT[0] - side}, ${feet + 0.05}, ${AT[1] - away}), ${Math.PI})`);
      await run(`player.set("pitch", ${pitch.toFixed(3)})`);
      const many = { wall: 24, sacks: 8, pieces: 20 }[what] ?? 5;
      await page.until(async () => Number(await ask(`${DEMO}.count()`)) === many, 20000);
      await Bun.sleep(name === 'wall' ? 5000 : 800);
      await ask('module("weapons").hands.set("shown", false)');
      await ask('module("hud")._layer.set_visible(false)');
      await page.shot(join(o.out, `${sky}-${name}.png`));
      if (name === 'wall' && !['rain'].includes(sky)) {                    // a still picture: what changes in it flickers
        const a = await fields(page);
        await Bun.sleep(150);
        const d = apart(a, await fields(page));
        console.log(`${sky}: ${d.toFixed(2)} apart after 0.15 s`);
        if (d > 1) { bad++; console.log('FLICKER'); }
      }
    }
  }
  const card = await page.eval('CARD.programs()');
  console.log(`programs: ${card.programs}, the most textures of one: ${card.most} of 16`);
  for (const names of card.over) { bad++; console.log(`TOO MANY TEXTURES (${names.length}): ${names.join(' ')}`); }
  for (const [, text] of refused(page).slice(0, 5)) { bad++; console.log('REFUSED', text.slice(0, 300)); }
  for (const [, text] of page.log.filter(([, t]) => /^(SCRIPT )?ERROR|shader:/i.test(t)).slice(0, 5)) { bad++; console.log(text.slice(0, 300)); }
} finally { page.close(); server.stop(true); }
if (bad) { console.log(`FAILED: ${bad}`); process.exit(1); }
