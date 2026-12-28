#!/usr/bin/env bun
// The effects on the screens of the players: other windows, real pixels (a Retina display has 2 in each point), a change while playing, and
// a card with 16 textures for a program (card.mjs). In each cloud it looks for straight cuts (cuts.mjs).
//   effects.mjs --profile <dir of agent_queue.py> [--out build/effects] [--root <web build>] [--card mac | own] [--screens 0,3] [--looks] [--flashes] [--binary <browser>] [--port <of the page>]
// With --flashes: only the flashes of the guns, in fog. Without --looks: the clouds and the flashes. With it: also a picture of each other effect, the map and the menu, at the first of the screens. LOOK at them.
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { MAC } from './card.mjs';
import { covered, cuts, pixels } from './cuts.mjs';
import { open, serve } from './page.mjs';
import { refused } from './picture.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string', default: join(ROOT, 'build/effects') }, root: { type: 'string', default: join(ROOT, 'build/web') }, card: { type: 'string', default: 'mac' },
  screens: { type: 'string' }, looks: { type: 'boolean' }, flashes: { type: 'boolean' }, binary: { type: 'string' }, port: { type: 'string', default: '0' } } });
// points of the page, real pixels in one of them
const SCREENS = [[[1208, 896], 2], [[1280, 720], 1], [[2048, 1152], 1.25], [[1400, 900], 1.5], [[2560, 1440], 1], [[1400, 900], 2], [[700, 1000], 2], [[500, 400], 1]];
const screens = o.screens ? o.screens.split(',').map((i) => SCREENS[+i]) : SCREENS;
const EYE = 'player.camera.global_position', WAY = '-player.camera.global_basis.z', fx = (code) => `module("fx").${code}`, at = (m) => `${EYE} + ${WAY} * ${m.toFixed(1)}`;
const CLOUDS = {
  c4: fx(`blast(${at(3)}, "c4")`), rocket: fx(`blast(${at(3)}, "heat", "", Vector3(0, 0, 0), ${WAY})`), grenade: fx(`blast(${at(3)}, "frag", "grass", Vector3(0, 1, 0))`),
  smoke: fx(`particles({"n": 40, "p": ${at(2)}, "jitter": 2.0, "tile": 0, "color": 0xc6c4bc, "alpha": 0.95, "size": [2.6, 5.4], "life": 6.0, "drag": 0.7})`),
  inside: fx(`particles({"n": 40, "p": ${EYE}, "jitter": 1.0, "tile": 17, "color": 0xb4b2aa, "alpha": 0.6, "size": [2.4, 5.4], "life": 6.0, "drag": 0.7})`),
  tyres: fx(`particles({"n": 30, "p": ${at(3)}, "jitter": 1.5, "tile": 18, "color": 0x7a6a55, "alpha": 0.5, "size": [0.8, 3.0], "life": 5.0, "drag": 1.0})`),
};
mkdirSync(o.out, { recursive: true });
const server = serve(o.root, { port: +o.port }), page = await open('about:blank', { profile: o.profile, ...(o.binary && { binary: o.binary }), size: screens[0][0], ratio: screens[0][1], before: o.card === 'mac' ? MAC : '' });
/** Runs an expression of the game (without the constants of its types: `Vector3.UP` is an error there). None of these gives a value. */
async function run(code) {
  const answer = await page.eval(`k16(${JSON.stringify(code)})`);
  if (answer !== '<null>') throw new Error(`${code}: ${answer}`);
}
const place = async (p, yaw, pitch) => { await run(`player.place(Vector3(${p}),${yaw})`); await run(`player.set("pitch",${pitch})`); };
const sky = (hour, weather) => run(`module("environment").set_env({"hour":${hour},"rate":0.0,"weather":"${weather}"}, true, false)`);
let bad = 0;
async function clouds(title, list) {
  for (const [name, code] of Object.entries(list)) {
    await run(fx('clear()'));
    await Bun.sleep(300);
    const file = join(o.out, `${title}-${name}`), before = await pixels(await page.shot(`${file}-0.png`));
    await run(code);
    let most = 0;
    const found = [];
    for (let i = 1; i <= 3; i++) {
      await Bun.sleep(400);
      const now = await pixels(await page.shot(`${file}-${i}.png`));
      most = Math.max(most, covered(before, now));
      found.push(...cuts(before, now).slice(0, 3).map((c) => `${i}: ${c.along} ${c.at} from ${c.from}, ${c.length} px`));
    }
    const fault = found.length ? 'CUT' : most < 0.05 ? 'NO CLOUD' : '';
    if (fault) bad++;
    console.log(`${title} ${name}: ${(most * 100).toFixed(0)} % covered ${fault} ${found.slice(0, 6).join('; ')}`);
  }
}
/** A flash is small: when the fog of the engine works on it, its whole square shows (#187). The game stands still, so that only the flash differs between the two pictures. */
async function flashes() {
  await sky(13, 'fog');
  await place('24,-0.93,-9', Math.PI, 0.05);
  await run('module("weapons").set("always_active", true)');
  await Bun.sleep(4000);
  const shots = [['pistol', 0], ['rifle', 1], ['sniper', 2]].map(([name, gun]) => [name, 'module("weapons").hands._flash', async () => {
    await run(`module("weapons").select(${gun})`); await Bun.sleep(2500);
    await run('module("weapons").trigger(true)'); await Bun.sleep(300); await run('module("weapons").trigger(false)');
  }, 'module("weapons").trigger(true)']);
  shots.push(['another player', 'module("fx").flashes', null, fx(`muzzle(${at(1.5)} + Vector3(0, 0.4, 0), player.camera.global_basis.x, 0)`)]);
  for (const [name, node, before, shoot] of shots) {
    await before?.();
    await Bun.sleep(1200);
    await run('Engine.set_time_scale(0.0)');
    await run(shoot); await Bun.sleep(200); await run('module("weapons").trigger(false)');
    await run(`${node}.set_process(false)`);
    const file = join(o.out, `flash-${name.replace(' ', '-')}`), now = await pixels(await page.shot(`${file}-1.png`));
    await run(`${node}.set_visible(false)`); await Bun.sleep(150);
    const without = await pixels(await page.shot(`${file}-0.png`)), size = covered(without, now);
    await run(`${node}.set_process(true)`);
    await run('Engine.set_time_scale(1.0)');
    const fault = !size ? 'NO FLASH' : size > 0.025 ? 'SQUARE' : '';
    if (fault) bad++;
    console.log(`flash of ${name}: ${(size * 100).toFixed(2)} % covered ${fault}`);
  }
}
const options = (list) => run(`module("environment").set_graphics(${JSON.stringify(list)})`);
const tap = async (code) => { await page.key(code, true); await Bun.sleep(80); await page.key(code, false); };
async function looks() {
  const YARD = ['24,-0.93,-9', Math.PI, -0.1], POND = ['29.5,-1.37,-17', 0, -0.2];
  const shot = async (name, wait = 120) => { await Bun.sleep(wait); await page.shot(join(o.out, `look-${name}.png`)); };
  const effect = async (name, code, wait) => { await run(fx('clear()')); await Bun.sleep(200); await run(code); await shot(name, wait); };
  await place(...YARD);
  await Bun.sleep(1500);
  await effect('fireball', fx(`blast(${at(9)}, "c4")`), 60);
  await effect('heat', fx(`blast(${at(9)}, "heat", "", Vector3(0, 0, 0), ${WAY})`), 40);
  await effect('muzzle', fx(`muzzle(${at(2)}, player.camera.global_basis.x, 1)`), 5);
  await effect('rocket', fx(`trail(${at(3)}, ${at(3)} + player.camera.global_basis.x * 5.0)`), 5);
  await effect('sparks', fx(`sparks(${at(2)}, Vector3(0, 1, 0), 60)`), 40);
  await effect('blood', fx(`blood(${at(2)}, ${WAY})`), 100);
  await effect('glass', fx(`impact(${at(2)}, Vector3(0, 1, 0), "glass")`), 150);
  await run(fx('clear()'));
  await options({ bloom: true, rays: true, fxaa: true, aa: true });
  await sky(15.01, 'clear');
  await place('24,-0.93,-9', -0.82, 0.15);      // into the sun
  await shot('sun', 4000);
  await run(fx(`blast(${at(3)}, "c4")`));
  await shot('sun-smoke', 900);
  await options({ aa: false, ssr: true });
  await sky(14.5, 'rain');
  await place('24,-0.93,-9', Math.PI, -0.35);
  await shot('puddles', 5000);
  await place(...POND);
  await shot('pond', 3000);
  await options({ bloom: false, rays: false, fxaa: false, ssr: false });
  await place(...YARD);
  // a page without the pointer of the user: the guns work all the same
  await run('module("weapons").set("always_active", true)');
  await run('module("weapons").select(2)');
  await Bun.sleep(2500);
  await run('module("weapons").hold_aim(true)'); await shot('sight', 2500);
  await run(fx(`blast(${at(12)}, "c4")`)); await shot('sight-smoke', 1200);
  await run('module("weapons").hold_aim(false)');
  await run('module("weapons").select(1)'); await Bun.sleep(2500);
  await run('module("weapons").trigger(true)'); await shot('shot', 60); await run('module("weapons").trigger(false)');
  await run('module("hud").grade(1.0, 0.0)'); await shot('death', 300); await run('module("hud").grade(0.0, 0.0)');
  await tap('KeyM'); await shot('map', 3000); await tap('KeyM');
  await tap('Escape'); await shot('menu', 1500); await tap('Escape');
  await page.resize([1500, 820], 1.5); await shot('resized', 2500);
  await tap('Escape');
  await sky(14.5, 'cloudy');
  await place('-450,-4.7,425', 1, -0.1); await shot('under-water', 1500);      // in the deepest lake near the houses
}
try {
  await page.send('Page.navigate', { url: `http://127.0.0.1:${server.port}/?debug&server=ws://127.0.0.1:9` });
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  console.log('card:', await page.eval(`(() => { const g = new OffscreenCanvas(4, 4).getContext('webgl2'), e = g.getExtension('WEBGL_debug_renderer_info'); return g.getParameter(e.UNMASKED_RENDERER_WEBGL) + ', textures of a program: ' + g.getParameter(0x8872) + ', units: ' + g.getParameter(0x8B4D); })()`));
  await sky(14.5, 'cloudy');
  await place('24,-0.93,-9', Math.PI, -0.3);
  await Bun.sleep(5000);
  for (const [i, [size, ratio]] of o.flashes ? [] : screens.entries()) {
    if (i) { await page.resize(size, ratio); await Bun.sleep(1500); }
    const title = `${size.join('x')}@${ratio}`;
    await clouds(title, i ? { c4: CLOUDS.c4, inside: CLOUDS.inside } : CLOUDS);
  }
  await page.resize([1280, 720], 1);
  await flashes();
  if (o.looks) {
    await page.resize(...screens[0]);
    await looks();
  }
  if (o.card === 'mac') {
    const card = await page.eval('CARD.programs()');
    console.log(`programs: ${card.programs}, the most textures of one: ${card.most} of 16`);
    for (const names of card.over) { bad++; console.log(`TOO MANY TEXTURES (${names.length}): ${names.join(' ')}`); }
  }
  for (const [, text] of refused(page).slice(0, 5)) { bad++; console.log('REFUSED', text.slice(0, 300)); }
  for (const [, text] of page.log.filter(([, t]) => /^(SCRIPT )?ERROR|shader:/.test(t)).slice(0, 5)) { bad++; console.log(text.slice(0, 300)); }
} finally { page.close(); server.stop(true); }
if (bad) { console.log(`FAILED: ${bad}`); process.exit(1); }
