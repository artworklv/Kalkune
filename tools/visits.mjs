#!/usr/bin/env bun
// How long a player waits: first visits with an empty profile and return visits with the same one, of this game and the old one in turn.
//   visits.mjs --profile <dir of agent_queue.py> [--old <web/dist of the old game>] [--rounds 3] [--shots <dir>] [--root <web build>] [--log] [--calls]
//   visits.mjs … --mbit 50         the network of a player and the headers of GitHub Pages (host.mjs), with a third visit after a release that changed no file
//   visits.mjs --live <address> [--live-old <address>] …   the pages of GitHub, with ?debug and a server that does not exist: nobody joins
// --log names the module of each frame over 0.5 s, --calls also the WebGL call that waited in it (--binary = a browser on another computer, with --port; --salt for a driver that keeps its programs, as on a Mac).
// A visit counts only when the world is in the picture at the moment "ready" and again at the yard (picture.mjs); else the tool fails.
// The driver keeps no files of its own, or the first visit would be no first one.
import { mkdirSync, rmSync } from 'node:fs';
import { loadavg } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { apart, check, fields } from './picture.mjs';
import { host } from './host.mjs';
import { NEW, OLD, PLACES } from './places.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, old: { type: 'string' }, rounds: { type: 'string', default: '3' }, shots: { type: 'string' }, log: { type: 'boolean' }, calls: { type: 'boolean' }, salt: { type: 'boolean' }, mbit: { type: 'string' }, busy: { type: 'string', default: '6' }, binary: { type: 'string' }, port: { type: 'string', default: '0' }, 'only-old': { type: 'boolean' }, live: { type: 'string' }, 'live-old': { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') } } });
const games = [...(o.live || !(o['live-old'] || o['only-old']) ? [['new', NEW, o.live ?? o.root]] : []), ...(o['live-old'] || o.old ? [['old', OLD, o['live-old'] ?? o.old]] : [])], times = {};
if (o.shots) mkdirSync(o.shots, { recursive: true });
let bad = 0;
const BUSY = +o.busy;      // load average: the browser alone makes 3 to 5. --busy 14 = also beside other work, then only the parts of one run are good numbers
const NO_SOCKET = `window.HELD = []; window.WebSocket = class {
  static CONNECTING = 0; static OPEN = 1; static CLOSING = 2; static CLOSED = 3;
  readyState = 0;
  constructor(url) { HELD.push(String(url)); setTimeout(() => { this.readyState = 3; this.onerror?.({}); this.onclose?.({ code: 1006, reason: '', wasClean: false }); }, 50); }
  addEventListener(kind, f) { this['on' + kind] = f; } removeEventListener() {} send() {} close() {}
};`;
/** What came over the network until now: requests, the most at one time, MB, how long something was on its way, faults. */
function network(list) {
  const own = list.filter((r) => r.end && !r.cached), marks = own.flatMap((r) => [[r.begin, 1], [r.end, -1]]).sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  let now = 0, most = 0, busy = 0, since = 0;
  for (const [t, d] of marks) { if (!now) since = t; most = Math.max(most, now += d); if (!now) busy += t - since; }
  const faults = list.filter((r) => r.status >= 400).length, big = own.toSorted((a, b) => b.end - b.begin - a.end + a.begin).slice(0, 3).map((r) => `${r.url.split('/').pop()} ${(r.end - r.begin).toFixed(1)} s`);
  return `[${own.length} requests, ${most} at once, ${(own.reduce((n, r) => n + r.bytes, 0) / 1e6).toFixed(0)} MB, ${busy.toFixed(1)} s busy, ${list.length - own.length} cached or open, ${faults} faults; ${big.join(', ')}]`;
}
// the frames of the loading, and when the game said that a module is ready. FIRST = the first page shows: the engine start before it is one long frame
const FRAMES = `window.LONG = []; window.SAID = []; window.WAITS = []; window.FIRST = 0; { let was = performance.now(); const f = () => { const now = performance.now(); if (now - was > 500) LONG.push([was, now - was]);
  if (!FIRST && document.readyState === 'complete' && !document.getElementById('status')) FIRST = now; was = now; requestAnimationFrame(f); }; requestAnimationFrame(f);
  const log = console.log; console.log = (...a) => { SAID.push([performance.now(), String(a[0])]); log(...a); }; }`;
// each WebGL call of the page that took more than 15 ms
const CALLS = `{ const P = WebGL2RenderingContext.prototype; for (const k of Object.getOwnPropertyNames(P)) { const f = Object.getOwnPropertyDescriptor(P, k).value; if (typeof f !== 'function') continue;
  P[k] = function (...a) { const from = performance.now(), out = f.apply(this, a), ms = performance.now() - from; if (ms > 15) WAITS.push([k, from, ms]); return out; }; } }`;
// other numbers and names in the texts of the shaders, for a driver that keeps its programs when the profile is new
const salt = () => { const n = String(Math.random()).slice(2, 5); return `{ const P = WebGL2RenderingContext.prototype, f = P.shaderSource; P.shaderSource = function (s, t) { return f.call(this, s, t.replaceAll('1.055)', '1.0550${n})').replaceAll('1.055 *', '1.0550${n} *').replaceAll('0.305306', '0.3053${n}6')); }; }`; };
/** Each frame over 0.5 s after the first page, with the module that worked in it: the first one that is ready after the frame began. */
const longest = async (page) => {
  const { long, said, waits, first } = await page.eval('({ long: LONG, said: SAID, waits: WAITS, first: FIRST })'), ready = said.filter(([, t]) => /^\w+: \d+ ms$/.test(t));
  return long.filter(([at]) => at >= first).map(([at, ms]) => {
    const next = ready.find(([t]) => t > at)?.[1].split(':')[0], by = {};
    for (const [k, from, n] of waits) if (from < at + ms && from + n > at) by[k] = (by[k] ?? 0) + n;
    const calls = Object.entries(by).sort((a, b) => b[1] - a[1]).slice(0, 2).map(([k, n]) => ` ${k} ${(n / 1000).toFixed(2)}`).join('');
    return { ms, text: `${(at / 1000).toFixed(1)} s ${next === 'menu' ? 'first picture' : next ?? 'game'} ${(ms / 1000).toFixed(2)}${calls && ` (${calls.trim()})`}` };
  });
};
for (let round = 1; round <= +o.rounds; round++) {
  for (const [name, game, root] of games) {
    const profile = join(o.profile, `visit-${name}`), far = root.startsWith('http'), server = far ? null : o.mbit ? host(root, { port: +o.port, mbit: +o.mbit }) : serve(root, { port: +o.port, headers: { 'cache-control': 'max-age=3600' } });
    rmSync(profile, { recursive: true, force: true });
    for (const visit of o.mbit ? ['first', 'return', 'release'] : ['first', 'return']) {
      if (visit === 'release') server.release();
      // another program on all cores doubled the times once: wait for a quiet machine, and a visit under load gives no number
      for (let i = 0; i < 40 && !o.binary && loadavg()[0] > BUSY; i++) await Bun.sleep(5000);
      const page = await open('about:blank', { profile, env: { __GL_SHADER_DISK_CACHE: '0' }, network: true, ...(o.binary && { binary: o.binary }) }), began = Date.now(), shot = async (n) => { if (o.shots) await page.shot(join(o.shots, `${name}-${visit}-${round}-${n}.png`)); };
      const load0 = loadavg()[0].toFixed(1);
      try {
        // the old game opens its socket in the page. Before its first script the page gets one that never leaves the computer.
        if (name === 'old') await page.send('Page.addScriptToEvaluateOnNewDocument', { source: NO_SOCKET });
        await page.send('Page.addScriptToEvaluateOnNewDocument', { source: FRAMES + (o.calls ? CALLS : '') + (o.salt && visit === 'first' ? salt() : '') });
        await page.send('Page.navigate', { url: far ? root + new URL(game.url(0)).search : game.url(server.port) });
        await page.until(() => (game.open ?? game.ready)(page), o.live ? 600000 : 150000);
        const time = (Date.now() - began) / 1000, traffic = network(page.net()), at = await fields(page);
        await shot('ready');
        await Bun.sleep(3000);
        const d = apart(at, await fields(page)), frames = await longest(page);
        if (d > 12) throw new Error(`${name} ${visit}: NO NUMBER, 3 s after "ready" the picture is another one (${d.toFixed(1)} apart)`);
        if (!o.binary && loadavg()[0] > 1.6 * BUSY) throw new Error(`${name} ${visit}: NO NUMBER, the load of the machine is ${loadavg()[0].toFixed(1)}`);
        await game.go(page, PLACES['yard noon']);
        for (let tries = 5; ; tries--) {
          await Bun.sleep(3500);
          try { await check(page, name, 'yard noon', { load: await game.load?.(page) }); break; } catch (e) { if (!tries) throw e; }
        }
        await shot('yard');
        const asked = page.sockets(), wrong = asked.filter((u) => name === 'old' || new URL(u).hostname !== '127.0.0.1');
        if (wrong.length) { console.log(`STOP: ${name} asked for a socket: ${wrong}`); process.exit(2); }
        ((times[name] ??= {})[visit] ??= []).push(time);
        console.log(name, visit, round, time.toFixed(1), 's,', frames.length, `frames over 0.5 s, the longest ${(Math.max(0, ...frames.map((f) => f.ms)) / 1000).toFixed(2)}, load`, load0, traffic, `sockets ${asked.length}${name === 'old' ? `, held back ${await page.eval('JSON.stringify(window.HELD ?? "no stub")')}` : ''}`, page.log.find(([, t]) => t?.startsWith?.('programs:'))?.[1] ?? '', o.log || o.calls ? `frames over 0.5 s: ${frames.map((f) => f.text).join(', ')}` : '', o.log ? (await page.eval('SAID')).filter(([, t]) => /: \d+ ms|ready in|^load/.test(t)).map(([at, t]) => `${(at / 1000).toFixed(1)} ${t.slice(0, 300)}`).join(' | ') : '');
      } catch (e) { bad++; console.log(e.message); } finally { await page.quit(); }
    }
    server?.stop(true);
    rmSync(profile, { recursive: true, force: true });
  }
}
for (const [name, t] of Object.entries(times)) for (const [visit, list] of Object.entries(t)) console.log(name.padEnd(4), visit.padEnd(7), list.map((s) => s.toFixed(1)).join('  '), ' median', list.toSorted((a, b) => a - b)[list.length >> 1].toFixed(1), 's');
if (bad) { console.log(`FAILED: ${bad} visits without their world`); process.exit(1); }
