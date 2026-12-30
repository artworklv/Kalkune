#!/usr/bin/env bun
// The game without a page (the app) with other players, on a server of this computer only (issue #277, part 2).
//   app_play.mjs --server <dir of kalkune-16-server with target/release/k16-server>
//                [--newer <a k16-server with the next protocol>] [--window "<command that gives a display>"] [--stall 40] [--port 8941]
//                [--godot <the engine, or a build of the app>] [--out build/app_play]
// Anna, Boris and Dana are games without a page (game/tests/app_play.gd). Boris only watches (a spectator): the server gives the zombies
// to the nearest living player, and so they are all Anna's. The checks:
// 1. All get `welcome`. Anna and Dana, two players, see each other; then Dana leaves. Boris sees Anna.
// 2. Anna starts a siege and takes a car, so the server gives her zombies and the car to move. Her window goes away for 20 s
//    (--window: she has a real window, and it is minimized; without it she runs --headless, where the engine draws nothing either).
//    In this time Boris must see her zombies walk and her car jump.
// 3. The thread of her game stands still for --stall s. The server ends a silent link after 30 s: her link must live, and Boris
//    must still have her in his list.
// 4. --newer: that server refuses a game with the protocol of today. It must say so and not join.
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, newer: { type: 'string' }, window: { type: 'string' }, stall: { type: 'string', default: '40' },
  port: { type: 'string', default: '8941' }, godot: { type: 'string', default: 'godot' }, out: { type: 'string', default: join(ROOT, 'build/app_play') } } });
if (!o.server) { console.error('use: tools/app_play.mjs --server <dir of kalkune-16-server> [--newer <binary>] [--window "<command>"] [--stall 40]'); process.exit(2); }
const ORIGINS = 'http://127.0.0.1:5173,app://io.github.edgarmeinart.kalkune';
const HIDE = 60, SHOWN = 80, STALL = 85, LONG = Number(o.stall), END = STALL + LONG + 25;      // s after the `welcome` of Anna
mkdirSync(o.out, { recursive: true });
const t0 = performance.now(), now = () => (performance.now() - t0) / 1000, log = (text) => console.log(`${now().toFixed(1).padStart(6)} s  ${text}`);
let bad = 0;
const check = (ok, what) => { log(`${ok ? 'ok   ' : 'WRONG'} ${what}`); if (!ok) bad++; };
const all = [], homes = [];
const until = async (done, s, what) => { for (const end = now() + s; now() < end; await Bun.sleep(100)) if (done()) return true; log(`no ${what} in ${s} s`); return false; };

async function server(binary, port) {
  const p = spawn(resolve(binary), [], { cwd: resolve(o.server), stdio: ['ignore', 'pipe', 'pipe'],
    env: { ...process.env, K16_ADDR: `127.0.0.1:${port}`, K16_ORIGINS: ORIGINS, K16_SIEGE_FAST: '1', K16_COMMANDER_MODEL: 'off', K16_LOG: 'off', K16_DATA_DIR: '', ANTHROPIC_API_KEY: '' } });
  all.push(p);
  for (const end = now() + 20; now() < end; await Bun.sleep(200)) if (await fetch(`http://127.0.0.1:${port}/healthz`).then((r) => r.ok, () => false)) return true;
  return false;
}

/** A game without a page. `lines` = what it told, each with `at` (s of this tool). */
function player(name, port, options, window = '') {
  const home = mkdtempSync(join(tmpdir(), 'app-play-'));
  homes.push(home);
  const command = [...(window ? window.split(' ') : []), o.godot, '--path', join(ROOT, 'game'), ...(window ? ['--resolution', '640x360'] : ['--headless']), '--script', 'res://tests/app_play.gd', '--', ...options];
  const p = spawn(command[0], command.slice(1), { stdio: ['ignore', 'pipe', 'pipe'], env: { ...process.env, KALKUNE_SERVER: `ws://127.0.0.1:${port}/ws`, XDG_DATA_HOME: home } });
  all.push(p);
  const me = { name, lines: [], text: '', done: false };
  let rest = '';
  const take = (chunk) => {
    me.text += chunk;
    rest += chunk;
    for (let cut; (cut = rest.indexOf('\n')) >= 0; rest = rest.slice(cut + 1)) {
      const line = rest.slice(0, cut);
      if (line.startsWith('play: ')) me.lines.push({ at: now(), ...JSON.parse(line.slice(6)) });
    }
  };
  p.stdout.on('data', (d) => take(String(d)));
  p.stderr.on('data', (d) => take(String(d)));
  p.on('exit', () => { me.done = true; writeFileSync(join(o.out, `${name}.log`), me.text); });
  me.said = (key) => me.lines.find((l) => key in l);
  me.between = (from, to) => me.lines.filter((l) => 's' in l && l.at >= from && l.at < to);
  return me;
}
const sum = (list, f) => list.reduce((n, l) => n + f(l), 0);
const faults = (p) => p.text.split('\n').filter((l) => /^\s*(SCRIPT ERROR|ERROR):/.test(l));

try {
  check(await server(join(o.server, 'target/release/k16-server'), o.port), `a server of this computer at 127.0.0.1:${o.port}`);
  const anna = player('Anna', o.port, ['join=Anna', 'siege=2', 'sit=4', `hide=${HIDE}`, `show=${SHOWN}`, `stall=${STALL}`, `long=${LONG}`, `end=${END}`], o.window);
  check(await until(() => anna.said('welcome'), 600, 'welcome of Anna'), `Anna gets \`welcome\`: player ${anna.said('welcome')?.welcome}, origin ${anna.said('welcome')?.origin}`);
  const from = anna.said('welcome').at;
  const boris = player('Boris', o.port, ['watch=1', `end=${END}`]), dana = player('Dana', o.port, ['join=Dana', 'end=12']);
  check(await until(() => boris.said('welcome') && dana.said('welcome'), 120, 'welcome of Boris and Dana'), `Boris (a spectator) and Dana get \`welcome\`: ${boris.said('welcome')?.welcome} and ${dana.said('welcome')?.welcome}, ${(Math.max(boris.said('welcome').at, dana.said('welcome').at) - from).toFixed(0)} s after Anna`);
  await until(() => dana.done, 40, 'end of Dana');
  check(now() - from < HIDE - 5, 'Dana is gone before the window of Anna goes away');
  await until(() => anna.done, END + 30, 'end of Anna');
  await until(() => boris.done, 90, 'end of Boris');

  check(anna.lines.some((l) => l.players?.includes('Dana')) && dana.lines.some((l) => l.players?.includes('Anna')), 'Anna and Dana see each other');
  const watched = boris.between(boris.said('welcome').at + 3, anna.lines.at(-1).at - 1);
  check(watched.length > END - 30 && watched.every((l) => l.players.includes('Anna')) && anna.lines.every((l) => !l.players?.includes('Boris')), `Boris sees Anna in each of ${watched.length} s; nobody sees a spectator`);
  // the window is away
  const [a, b] = [from + HIDE + 2, from + SHOWN - 1], hidden = anna.between(a, b), seen = boris.between(a, b);
  check(hidden.length >= 15 && hidden.every((l) => !l.draws), `the window of Anna is away for ${hidden.length} s (mode ${[...new Set(hidden.map((l) => l.window))]}: 1 = minimized), nothing is drawn`);
  check(hidden.every((l) => l.link && l.own > 0 && l.cars[0] > 0), `in this time she has ${Math.min(...hidden.map((l) => l.own))} to ${Math.max(...hidden.map((l) => l.own))} zombies and ${hidden[0]?.cars[0]} car of the server`);
  const frames = hidden.map((l) => l.frames).sort((x, y) => x - y);
  check(frames[0] >= 15, `her game goes on: ${frames[0]} to ${frames.at(-1)} frames in each second, the middle one ${frames[frames.length >> 1]} (the engine waits 6.9 ms after a frame that it does not draw; the server has 30 ticks)`);
  const walked = seen.filter((l) => l.moved[1] > 1).length, jumped = seen.filter((l) => l.cars[2] > 0.1).length;
  check(seen.length >= 15 && walked >= seen.length - 2 && seen.every((l) => l.own === 0), `Boris sees her zombies walk in ${walked} of ${seen.length} s: ${sum(seen, (l) => l.moved[1]).toFixed(0)} m together`);
  check(jumped >= seen.length - 2, `Boris sees her car jump in ${jumped} of ${seen.length} s: ${sum(seen, (l) => l.cars[2]).toFixed(1)} m`);
  // the thread of the game stands still
  const stood = anna.said('stood'), back = anna.lines.filter((l) => 's' in l && stood && l.at > stood.at);
  check(stood && stood.stood >= LONG, `the thread of her game stood still for ${stood?.stood.toFixed(1)} s`);
  check(back.length >= 5 && back.every((l) => l.link) && !anna.said('closed'), `her link lives after it: ${back.length} s more with the link, ping ${back.at(-1)?.ping} ms`);
  check(back.slice(2).every((l) => l.own > 0 && l.moved[0] > 1), `and she moves her zombies again: ${back.at(-1)?.own}`);
  const meanwhile = stood ? boris.between(stood.at - LONG + 1, stood.at - 1) : [], after = stood ? boris.between(stood.at + 2, stood.at + 12) : [];
  check(meanwhile.length >= LONG - 5 && meanwhile.every((l) => l.players.includes('Anna')), `Boris has her in his list in all ${meanwhile.length} s of it: the server did not end her link`);
  // what she moves stands while her game stands (the server gives her zombies to another living player, but there is none), and goes on after it
  check(meanwhile.slice(3).every((l) => l.cars[2] < 0.1 && l.moved[1] < 5) && after.filter((l) => l.cars[2] > 0.1 && l.moved[1] > 1).length >= after.length - 2,
    `her zombies and her car stand for Boris in this time and go on after it: ${sum(after, (l) => l.moved[1]).toFixed(0)} m and ${sum(after, (l) => l.cars[2]).toFixed(1)} m in ${after.length} s`);
  for (const p of [anna, boris, dana]) check(faults(p).length === 0, `${p.name}: no error of the engine or of a script${faults(p).length ? `: ${faults(p)[0]}` : ''}`);

  if (o.newer) {
    const port = Number(o.port) + 1;
    check(await server(o.newer, port), `a server with the next protocol at 127.0.0.1:${port}`);
    const carl = player('Carl', port, ['join=Carl', 'end=30', ...(o.window ? [`shot=${join(o.out, 'stale.png')}`] : [])], o.window);
    await until(() => carl.lines.some((l) => l.mode === 'menu') || carl.done, 600, 'answer for Carl');
    const no = carl.lines.find((l) => l.mode === 'menu');
    check(no?.closed === 'net.staleApp' && no.id === 0 && !no.link && !carl.said('welcome') && carl.lines.filter((l) => 'closed' in l).length === 1, `the game of today is refused and does not join: ${JSON.stringify(no)}`);
    check(no?.text === 'Your version of the game is old. Download the new version.', `it says: ${no?.text}`);
    await until(() => carl.done, 40, 'end of Carl');
  }
} finally {
  for (const p of all) p.kill();
  for (const home of homes) rmSync(home, { recursive: true, force: true });
}
log(bad ? `${bad} WRONG` : 'all right');
process.exit(bad ? 1 : 0);
