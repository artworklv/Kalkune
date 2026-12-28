#!/usr/bin/env bun
// The mouse turns the view again after each window that shows its pointer (#180), with real keys in the web build:
// mouse.mjs --profile <dir of agent_queue.py> --server <k16-server> [--tiles <dir>] [--web build/web] [--shots <dir>]
// The page runs with ?debug&menu: the menu follows the mouse as for a player.
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, server: { type: 'string' }, tiles: { type: 'string' }, web: { type: 'string', default: join(ROOT, 'build/web') }, shots: { type: 'string' } } });
const data = mkdtempSync(join(tmpdir(), 'k16-mouse-')), PORT = 18981;
const web = serve(resolve(o.web), { tiles: o.tiles }), origin = `http://127.0.0.1:${web.port}`;
const game = spawn(o.server, { env: { HOME: data, PATH: process.env.PATH, K16_ADDR: `127.0.0.1:${PORT}`, K16_ORIGINS: origin, K16_DATA_DIR: data }, stdio: 'ignore' });
// `refuse` = until this time the browser refuses the pointer, as Chrome does for a second after Esc
const before = `localStorage['k16.lang'] = 'en'; localStorage['k16.name'] = 'Mouse'; window.refuse = 0; window.asked = 0; { const lock = Element.prototype.requestPointerLock;
  Element.prototype.requestPointerLock = function (...how) { window.asked++; return performance.now() < window.refuse ? Promise.reject(new DOMException('refused', 'SecurityError')) : lock.apply(this, how)?.catch((e) => { window.why = e.name + ': ' + e.message + ' (activation ' + navigator.userActivation.isActive + ')'; throw e; }); }; }`;
const page = await open(`${origin}/?debug&menu&server=ws://127.0.0.1:${PORT}/ws${o.tiles ? `&tiles=${origin}/town` : ''}`, { profile: o.profile, before });
let bad = 0, x = 640;
const state = async (run) => JSON.parse(await page.eval(`(kalkune.debug(${JSON.stringify(JSON.stringify(run ? { run } : {}))}), kalkune.answer)`));
const value = async (run) => (await state(run)).value;
const tap = async (code) => { await page.key(code, true); await Bun.sleep(60); await page.key(code, false); };
const move = (to) => page.send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: (x = to), y: 300 });
/** The turn of the view for a move of the mouse. */
async function turn() {
  const was = (await state()).yaw;
  for (let i = 0; i < 5; i++) { await move(x > 900 ? 400 : x + 20); await Bun.sleep(30); }
  return Math.abs((await state()).yaw - was);
}
const locked = () => page.eval('!!document.pointerLockElement');
const shot = async (name) => { if (o.shots) { mkdirSync(o.shots, { recursive: true }); await page.shot(join(o.shots, `${name}.png`)); } };
function check(ok, what) { console.log(`${ok ? 'good' : 'BAD '} ${what}`); if (!ok) bad++; }
/** The view turns with the mouse and W walks; else the menu repairs it for the next case. */
async function lives(what, ms = 1000) {
  await Bun.sleep(ms);
  const by = await turn(), from = (await state()).at;
  await page.key('KeyW', true); await Bun.sleep(400); await page.key('KeyW', false);
  const to = (await state()).at, way = Math.hypot(to[0] - from[0], to[2] - from[2]);
  check(by > 0.02, `${what}: the mouse turns the view by ${by.toFixed(3)}${await locked() ? '' : `, the browser did not give it: ${await page.eval('window.why')}`}`);
  if (way < 0.05) console.log(`     (he walked ${way.toFixed(2)} m)`);
  if (by > 0.02) return;
  await value('module("menu").pause()'); await Bun.sleep(1500);
  await value('module("menu").resume()'); await Bun.sleep(1500);
}
const kit = async (what) => { await tap('KeyI'); await Bun.sleep(700); check(await value('module("weapons").inventory.open') === 'true' && !(await locked()), `${what}: the inventory is open and shows the pointer`); };

try {
  await page.send('Emulation.setFocusEmulationEnabled', { enabled: true });
  await page.click(5, 5);      // a browser without a window gives the pointer only after a click: before it, the page has no focus
  // Enter in the field of the name starts the load; after it the game may ask for one more key for the mouse
  await page.until(async () => { await tap('Enter'); await Bun.sleep(1500); return page.eval('!!window.kalkune?.debug'); }, 200000);
  await page.until(async () => (await value('module("menu")._ready_to_enter')) === 'true', 200000);
  await Bun.sleep(500);
  if (await value('module("menu")._waits') === 'true') await tap('Enter');
  await page.until(async () => { const s = await state(); return s.id > 0 && s.alive; }, 100000);
  await lives('the start', 2500);

  await kit('I'); await shot('open'); await tap('KeyI'); await lives('I closes the inventory'); await shot('closed');
  await kit('Esc'); await tap('Escape'); await lives('Esc closes the inventory');
  await kit('button');
  const done = await value('module("weapons").inventory._bottom.get_child(module("weapons").inventory._bottom.get_child_count() - 1).get_global_transform_with_canvas() * Vector2(20, 15)');
  const k = await value('get_viewport().get_screen_transform().get_scale().x');
  await page.click(...done.match(/[\d.]+/g).map((n) => Number(n) * Number(k)));
  await Bun.sleep(300);
  check(await value('module("weapons").inventory.open') === 'false', 'the button closes the inventory');
  await lives('the button');

  await tap('KeyM'); await Bun.sleep(500); await shot('map');
  await tap('KeyM'); await lives('the map');

  // Esc in the game (the browser takes the pointer), then the page of the menu, then Continue while the browser still refuses
  await page.eval('window.refuse = performance.now() + 1300; document.exitPointerLock()');
  await Bun.sleep(300);
  check(await value('module("menu").open_page') === 'menu', 'the pointer is gone: the pause');
  await tap('Enter'); await lives('Continue within the second of the refusal', 2300);
  // the same with the inventory: it comes back by itself …
  await kit('refusal'); await page.eval('window.refuse = performance.now() + 1300'); await tap('KeyI');
  await lives('a window closes within the second of the refusal', 2300);
  // … and at a click or a key when the browser refuses for longer
  for (const how of ['click', 'key']) {
    await kit(how); await page.eval('window.refuse = Infinity'); await tap('KeyI'); await Bun.sleep(3000);
    check(await value('module("menu").open_page') === '' && !(await locked()), `${how}: no pointer for 3 s, the game goes on without a menu`);
    await page.eval('window.refuse = 0'); await Bun.sleep(600);
    if (how === 'click') await page.click(); else await tap('KeyC');
    await lives(`the next ${how} after a long refusal`, 500);
  }

  // a dealer: he walks to the counter and uses the key F; Esc and F close the page
  const debug = (c) => page.eval(`kalkune.debug(${JSON.stringify(JSON.stringify(c))})`);
  const [sx, sz, sy, yaw] = JSON.parse(await value('[module("people").shops.list[0].at.origin.x, module("people").shops.list[0].at.origin.z, module("people").shops.list[0].at.origin.y, module("people").shops.list[0].yaw]'));
  const [px, pz] = [sx - 1.9 * Math.sin(yaw), sz - 1.9 * Math.cos(yaw)];
  await page.until(async () => { await debug({ place: [px, sy + 60, pz, yaw + Math.PI] }); return (await value('module("people").shops.list[0].built')) === 'true'; }, 60000);
  const deal = async () => {
    const ground = Number(await value('module("people").shops.list[0].counter.y'));
    await debug({ place: [px, ground + 0.3, pz, yaw + Math.PI] }); await Bun.sleep(1200);
    await tap('KeyF'); await Bun.sleep(700);
    check(await value('module("people").shop_open()') === 'true' && !(await locked()), 'the dealer is open and shows the pointer');
  };
  await deal(); await shot('dealer'); await tap('KeyF'); await lives('F closes the dealer');
  await deal(); await tap('Escape'); await lives('Esc closes the dealer');

  // a charge of 5 s at his feet, then the window; the player comes back without it and turns at once
  for (const what of ['the inventory', 'the dealer']) {
    await page.until(async () => (await state()).alive, 60000);
    if (what === 'the dealer') await deal();
    const at = (await state()).at;
    await debug({ send: { t: 'plant', p: [at[0] + 0.3, at[1] + 0.05, at[2] + 0.3], n: [0, 1, 0], fuse: 5 } });
    if (what === 'the inventory') await kit('death');
    await page.until(async () => !(await state()).alive, 15000);
    await Bun.sleep(700);
    check(await value('player.active') === 'false' && await value('module("weapons").inventory.open or module("people").shop_open()') === 'false', `death closes ${what}, a dead player does not walk`);
    await page.until(async () => (await state()).alive, 60000);
    await lives(`the life after a death in ${what}`, 1500);
  }
} finally {
  page.close(); web.stop(true); game.kill(); rmSync(data, { recursive: true, force: true });
}
console.log(bad ? `${bad} bad` : 'all good');
process.exitCode = bad || process.exitCode ? 1 : 0;
