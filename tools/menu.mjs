#!/usr/bin/env bun
// The pages of the menu in the web build with real clicks and keys, in three languages and two sizes, with pictures to LOOK at: the page before the engine, its
// error, the first visit in the language of the browser, the first page, Controls, Settings, Guide, Credits. With a server also the pause and Time and weather.
//   menu.mjs --profile <dir of agent_queue.py> [--binary <k16-server>] [--tiles <dir of the streamed files>] [--root build/web] [--out build/menu]
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, binary: { type: 'string' }, tiles: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/menu') } } });
const PORT = 5217, GAME = 8817, LANGS = { en: 1324, lv: 1540, ru: 1756 }, SIZES = [[1280, 720], [1920, 1080]];      // the middle of each language on the stage of 1920 x 1080
const ROWS = { controls: 730, guide: 782, settings: 834, credits: 886 }, TABS = { controls: 5, settings: 6, credits: 3, guide: 1 };      // (the tab of the front is there only with a server)
rmSync(o.out, { recursive: true, force: true });
mkdirSync(o.out, { recursive: true });
const t0 = performance.now(), say = (...a) => console.log(`${((performance.now() - t0) / 1000).toFixed(1).padStart(6)} s `, ...a);
let bad = 0, page = null, web = null, srv = null, size = SIZES[0];
const check = (ok, what) => { say(ok ? 'ok   ' : 'WRONG', what); if (!ok) bad++; };
const snap = (name) => page.shot(join(o.out, `${name}.png`));
const browser = (langs) => `Object.defineProperty(navigator, 'languages', { get: () => ${JSON.stringify(langs)} }); window.SOUNDS = []; /* the engine makes one too, with options */ const Real = window.AudioContext; window.AudioContext = class extends Real { constructor(...a) { super(...a); if (!a.length) SOUNDS.push(this); } };`;
const NEW = 'localStorage.clear();';
const press = async (code) => { await page.key(code, true); await Bun.sleep(50); await page.key(code, false); await Bun.sleep(150); };
async function click(x, y) {
  const at = { x: x * size[0] / 1920, y: y * size[1] / 1080, button: 'left', clickCount: 1 };
  for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) { await page.send('Input.dispatchMouseEvent', { ...at, type }); await Bun.sleep(60); }
  await Bun.sleep(250);
}
async function load(langs, more = '', query = '', from = PORT) {
  await page?.quit();
  page = await open(`http://127.0.0.1:${from}/${query}`, { profile: o.profile, size, before: browser(langs) + more });
}
const there = () => page.until(() => page.eval("!document.getElementById('status')"), 120000).then(() => Bun.sleep(2500));

/** The page before the engine: it hangs at the engine, or the engine is not there. */
async function before() {
  const file = (path) => join(o.root, path === '/' ? 'index.html' : path);
  const slow = Bun.serve({ port: 0, hostname: '127.0.0.1', idleTimeout: 60, async fetch(req) {
    const { pathname } = new URL(req.url);
    if (pathname.endsWith('.wasm')) await Bun.sleep(20000);
    if (pathname === '/index.js' && req.headers.get('referer')?.includes('?lost') || !existsSync(file(pathname)) || !statSync(file(pathname)).isFile()) return new Response('no', { status: 404 });
    return new Response(Bun.file(file(pathname)));
  } });
  try {
    for (const l of Object.keys(LANGS)) {
      for (size of SIZES) {
        await load([l], NEW, '', slow.port);
        await page.until(() => page.eval("document.getElementById('status')?.style.visibility === 'visible' && document.fonts.status === 'loaded'"));
        await Bun.sleep(700);
        await snap(`load-${size[1]}-${l}`);
      }
      await load([l], `${NEW} { const later = window.setTimeout; window.setTimeout = (f, ms, ...a) => later(f, Math.min(ms, 20), ...a); }`, '?lost', slow.port);
      await page.until(() => page.eval("!!document.querySelector('#status-notice button')"), 30000);
      await snap(`error-${l}`);
      say('the error:', await page.eval("document.getElementById('status-notice').innerText.replaceAll('\\n', ' / ')"), '|', await page.eval('document.title'));
      page.faults.length = 0;      // this fault was made
    }
  } finally { page?.close(); page = null; slow.stop(true); }
}

async function first() {
  const seen = new Set();
  size = SIZES[1];
  for (const [langs, l] of [[['lv-LV', 'en'], 'lv'], [['de-DE', 'ru'], 'ru'], [['fr'], 'en']]) {
    await load(langs, NEW, `?${HERE}`);
    await there();
    await snap(`visit-${l}`);
    if (o.binary && l === 'en') say('the numbers:', await (await fetch(`http://127.0.0.1:${GAME}/healthz`)).text());
    check((await page.eval('document.documentElement.lang')) === l, `the first visit with ${langs} marks ${l}`);
    if (l !== 'en') continue;
    check((await page.eval('SOUNDS.length')) === 0, 'no sound before a click');
    await press('Enter');
    await page.until(() => page.eval("SOUNDS.length === 1 && SOUNDS[0].state === 'running'"), 20000).catch(() => {});
    check((await page.eval('SOUNDS.map((c) => c.state).join()')) === 'running', 'after it the sound runs');
  }
  for (size of SIZES) {
    await page.resize(size);
    for (const [l, x] of Object.entries(LANGS)) {
      await click(x, 62);
      await snap(`front-${size[1]}-${l}`);
      check((await page.eval('document.documentElement.lang')) === l, `a click on ${l}`);
      for (const [name, y] of Object.entries(ROWS)) {
        await click(180, y);
        await Bun.sleep(name === 'guide' || name === 'credits' ? 900 : 300);
        if (seen.has(name)) for (let i = 1; i < TABS[name]; i++) await press('ArrowLeft');      // the page keeps its last tab
        seen.add(name);
        if (TABS[name] > 1) { await press('Enter'); await Bun.sleep(200); }
        for (let i = 0; i < TABS[name]; i++) {
          if (i) { await press('ArrowRight'); await press('Enter'); await Bun.sleep(200); }
          if (!i || size === SIZES[0]) await snap(`${name}${i || ''}-${size[1]}-${l}`);
        }
        await press('Escape');
      }
    }
  }
  await page.resize([2560, 1080]);      // a wide window: the picture covers it, nothing is cut
  await Bun.sleep(600);
  await snap('front-wide-ru');
}

const data = mkdtempSync(join(tmpdir(), 'k16-menu-')), HERE = `server=ws://127.0.0.1:${GAME}/ws&tiles=http://127.0.0.1:${PORT}/town`;
async function up() {
  srv = spawn(resolve(o.binary), [], { env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${GAME}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_HORDE: '0', K16_DATA_DIR: data }, stdio: 'ignore' });
  await Bun.sleep(900);
}

async function game() {
  size = SIZES[0];
  await load(['en'], '', `?debug&${HERE}`);
  const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await ask('module("net").play("Anna", 0, {})');
  await page.until(async () => Number(await ask('module("net").my_id')) > 0, 90000);
  await Bun.sleep(2500);
  for (const l of Object.keys(LANGS)) {
    await ask(`module("menu")._start._choose_language("${l}")`);
    for (const what of ['menu', 'envpage', 'settings', 'credits']) {
      await ask(`module("menu").pause("${what}")`);
      await Bun.sleep(700);
      await snap(`game-${what}-${l}`);
      await press('Escape');
      if (what !== 'menu') await press('Escape');
      await ask('module("menu").resume()');
    }
  }
}

try {
  web = serve(o.root, { port: PORT, tiles: o.tiles });
  await before();
  if (o.binary) await up();
  await first();
  if (page.faults.length) { bad++; say(`${page.faults.length} faults of the page`); }
  if (o.binary) { await game(); if (page.faults.length) { bad++; say(`${page.faults.length} faults in the game`); } }
} catch (e) {
  bad++;
  say('WRONG', e.stack);
  await page?.shot(join(o.out, 'fault.png')).catch(() => {});
} finally {
  page?.close();
  web?.stop(true);
  srv?.kill('SIGTERM');
  rmSync(data, { recursive: true, force: true });
}
console.log(bad ? `FAILED: ${bad}` : 'all good');
process.exit(bad ? 1 : 0);
