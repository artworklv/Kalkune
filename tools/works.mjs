#!/usr/bin/env bun
// The sandbag walls in the web build, on the meadow west of house 20. Without --frames: pictures of a curve, a slope and the stages by day, night and
// in rain: LOOK at them. With --frames: the time of a frame without walls, with 40 pieces in view (the most of the players in a sector) and with
// 400 (the most on the map), in turn on the same page; and the time of the script.
//   works.mjs --profile <dir of agent_queue.py> [--frames] [--rounds 9] [--out build/works] [--root <web build>]
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { MAC } from './card.mjs';
import { open, serve } from './page.mjs';
import { apart, fields, refused } from './picture.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string', default: join(ROOT, 'build/works') }, root: { type: 'string', default: join(ROOT, 'build/web') }, frames: { type: 'boolean' }, rounds: { type: 'string', default: '9' } } });
const PI = Math.PI, SACKS = [24, 18, 12, 30], STRAIGHT = 0, CORNER = 1, LOW = 2, EMBRASURE = 3;
mkdirSync(o.out, { recursive: true });
const server = serve(o.root), page = await open('about:blank', { profile: o.profile, size: [1920, 1080], before: o.frames ? '' : MAC });
const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
async function run(code) {
  const answer = await ask(code);
  if (!['<null>', 'true'].includes(answer)) throw new Error(`${code}: ${answer}`);
}
const heights = new Map();
async function ground(x, z) {
  const key = `${x.toFixed(2)}, ${z.toFixed(2)}`;
  if (!heights.has(key)) heights.set(key, Number(await ask(`module("territory").ground(${key})`)));
  if (!Number.isFinite(heights.get(key))) throw new Error(`no ground at ${key}`);
  return heights.get(key);
}
let last = 0;
const row = async (k, x, z, yaw = 0, share = 1) => [++last, k, x, await ground(x, z), z, yaw, Math.round(share * SACKS[k] * 10), SACKS[k], 1, 16];
/** Pieces of 2 m one after the other from (x, z), each turned by `turn`. */
async function line(kinds, x, z, yaw = 0, turn = 0) {
  const out = [];
  for (const k of kinds) {
    x += Math.cos(yaw); z -= Math.sin(yaw);
    out.push(await row(k, x, z, yaw));
    x += Math.cos(yaw); z -= Math.sin(yaw);
    yaw += turn;
  }
  return out;
}
const show = async (rows) => {
  await run(`module("works").demo(${JSON.stringify(rows)})`);
  await page.until(async () => { const s = JSON.parse(await ask('module("works").stats()')); return s.pieces === rows.length && s.waiting === 0 && (s.loaded || !rows.length); }, 60000);
};
const sky = (hour, weather) => run(`module("environment").set_env({"hour":${hour.toFixed(2)},"rate":0.0,"weather":"${weather}"}, true, false)`);
async function eye(x, z, yaw, pitch) {
  await run(`player.place(Vector3(${x}, ${await ground(x, z) + 0.05}, ${z}), ${yaw.toFixed(3)})`);
  await run(`player.set("pitch", ${pitch.toFixed(3)})`);
}
let bad = 0;
async function pictures() {
  await page.until(async () => /Node3D/.test(await ask('module("players")._shadow')), 20000);
  await run('module("players").set("process_mode", 4)');
  await run('module("players")._shadow.set("visible", false)');      // the sun is behind the eye
  const curve = await line([STRAIGHT, STRAIGHT, STRAIGHT, EMBRASURE, STRAIGHT, STRAIGHT], -92.5, -36.5, -0.75, 0.3);
  const corner = [...await line([LOW, LOW], -95.2, -32), await row(CORNER, -90.53, -32.53), await row(STRAIGHT, -89.29, -31.29, -PI / 4)];
  const stages = [];
  for (const [i, share] of [1, 0.7, 0.45, 0.2, 0].entries()) for (const k of [0, 1, 2, 3]) stages.push(await row(k, -94 + 3 * i, -36 + 3.5 * k, 0, share));
  const slope = [...await line([STRAIGHT, STRAIGHT, STRAIGHT], -62.5, 147, PI / 2), ...await line([STRAIGHT, STRAIGHT, STRAIGHT], -61, 142.5)];      // one up the hill, one across it
  const bank = await line([STRAIGHT, STRAIGHT, STRAIGHT], 24, -19.5, PI / 2);
  console.log('the bank of the pond:', (Math.atan2(await ground(24, -19.5) - await ground(24, -25.5), 6) * 180 / PI).toFixed(1), 'degrees');
  const VIEWS = {
    'curve-front': [curve, -86.5, -41, PI, -0.2], 'curve-near': [curve, -84.8, -38, PI + 0.2, -0.35], 'curve-back': [curve, -86.5, -29.5, 0, -0.25], 'curve-top': [curve, -88.6, -36.6, PI - 0.6, -0.9],
    corner: [corner, -90.6, -36.2, PI, -0.35], stages: [stages, -88, -41.5, PI, -0.3], 'stages-far': [stages, -88, -78, PI, -0.02], slope: [slope, -58.5, 138, PI, -0.2], 'slope-side': [slope, -56.5, 146, PI / 2, -0.2], bank: [bank, 18.5, -21.5, -PI / 2, -0.25],
  };
  for (const [name, [hour, weather]] of Object.entries({ noon: [12, 'clear'], night: [21, 'clear'], rain: [14.5, 'rain'] })) {
    await sky(hour, weather);
    for (const [view, [rows, ...at]] of Object.entries(VIEWS)) {
      await show(rows);
      await eye(...at);
      await Bun.sleep(view === 'curve-front' ? 5000 : ['slope', 'bank'].includes(view) ? 4000 : 900);
      await ask('module("weapons").hands.set("shown", false)');
      await ask('module("hud")._layer.set_visible(false)');
      await page.shot(join(o.out, `${name}-${view}.png`));
      if (view.startsWith('curve') && weather === 'clear') {      // a still picture: what changes in it flickers
        const a = await fields(page);
        await Bun.sleep(150);
        const d = apart(a, await fields(page));
        if (d > 1) { bad++; console.log(`${name} ${view}: FLICKER, ${d.toFixed(2)} apart`); }
      }
    }
  }
  const card = await page.eval('CARD.programs()');
  console.log(`programs: ${card.programs}, the most textures of one: ${card.most} of 16`);
  bad += card.over.length;
}
async function frames() {
  await sky(12, 'clear');
  const view = [], map = [];
  for (const [i, k] of [0, 0, 3, 2, 0].entries()) view.push(...await line(Array(8).fill(k), -96, -44 + 7 * i));
  map.push(...view);
  for (let a = 0; a < 9; a++) for (let i = 0; i < 40; i++) map.push(await row(i % 4, -130 + 30 * a + 3 * (i % 8), -150 + 30 * (a % 3) + 5 * Math.floor(i / 8)));
  const PLANS = { 'no walls': [], '40 in view': view, '400 on the map': map }, times = {};
  await eye(-88, -49.5, PI, -0.12);
  await Bun.sleep(15000);
  for (const [name, hour] of [['noon', 12], ['night', 21]]) {
    await sky(hour, 'clear');
    await Bun.sleep(4000);
    for (let r = 0; r < +o.rounds; r++) for (const [title, rows] of Object.entries(PLANS)) {
      await show(rows);
      await Bun.sleep(1000);
      const t = await page.frames(150);
      const one = (times[`${name}, ${title}`] ??= { ms: [], p95: [] });
      one.ms.push(+t[75].toFixed(2)); one.p95.push(+t[142].toFixed(2));
      if (!r) await page.shot(join(o.out, `frames-${name}-${title.replaceAll(' ', '-')}.png`));
    }
  }
  const middle = (list) => list.toSorted((a, b) => a - b)[list.length >> 1];
  for (const [title, t] of Object.entries(times)) {
    const none = times[`${title.split(',')[0]}, no walls`];
    console.log(title.padEnd(24), 'median', middle(t.ms).toFixed(2), '95 %', middle(t.p95).toFixed(2), '| against no walls in the same round', middle(t.ms.map((v, i) => v - none.ms[i])).toFixed(2), '| rounds', t.ms.join(' '));
  }
  // what the walls add to a frame, when nothing hides behind a house
  await run('get_node("Occlusion").set("enabled", false)');
  // the scene itself changes between two numbers of draw calls from frame to frame (55 apart): the smaller one counts
  const load = async () => { await Bun.sleep(2500); const l = []; for (let i = 0; i < 25; i++) { l.push([Number(await ask('RenderingServer.get_rendering_info(2)')), Number(await ask('RenderingServer.get_rendering_info(1)'))]); await Bun.sleep(60); } return l.reduce((a, b) => (b[0] < a[0] ? b : a)); };
  await show([]);
  const none = await load();
  for (const title of ['40 in view', '400 on the map']) {
    await show(PLANS[title]);
    const with_ = await load();
    console.log(`${title}: ${with_[0] - none[0]} draw calls and ${with_[1] - none[1]} triangles more in all passes;`, await ask('module("works").stats()'));
  }
  const script = (code) => page.eval(`(() => { const run = (c) => { const from = performance.now(); for (let i = 0; i < 400; i++) k16(c); return performance.now() - from; }; run('1'); const none = run('1'); return (run(${JSON.stringify(code)}) - none) / 400; })()`);
  console.log('script, 400 pieces, nothing changes:', (await script('module("works")._process(0.004)')).toFixed(3), 'ms for a frame');
  console.log('script, one new piece:', (await script('module("works")._make(module("works").pieces[1])')).toFixed(3), 'ms');
  console.log('script, the picture of its cell:', (await script('module("works").cells.values()[0].set("dirty", true) or module("works")._draw()')).toFixed(3), 'ms');
}
try {
  await page.send('Page.navigate', { url: `http://127.0.0.1:${server.port}/?debug&server=ws://127.0.0.1:9` });
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await (o.frames ? frames() : pictures());
  for (const [, text] of refused(page).slice(0, 5)) { bad++; console.log('REFUSED', text.slice(0, 300)); }
  for (const [, text] of page.log.filter(([, t]) => /^(SCRIPT )?ERROR|shader:/i.test(t)).slice(0, 5)) { bad++; console.log(text.slice(0, 300)); }
} finally { page.close(); server.stop(true); }
if (bad) { console.log(`FAILED: ${bad}`); process.exit(1); }
