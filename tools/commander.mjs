#!/usr/bin/env bun
// The commander of the horde (#150) in the web build, with real keys and clicks against a private server of kalkune-16-server: a feint, a cut
// road that the player opens, a nest, the map in three languages and two sizes, a lost link, a boss in the warning. LOOK at the pictures.
//   commander.mjs --binary <k16-server> --profile <dir of agent_queue.py> --tiles <dir of the streamed files> [--root build/web] [--out build/commander]
//   commander.mjs … --old          a server without a commander: no fault, and nothing of him shows
// The war file of the server gets the orders before the player joins: the tool does not wait for the choice of the commander. The mouse has no lock
// in a browser without a window, so the tool turns the view; the shots, the magazine and the map come from real clicks and keys.
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, openSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { binary: { type: 'string' }, profile: { type: 'string' }, tiles: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/commander') }, old: { type: 'boolean' } } });
const PORT = 5211, GAME = 8811, WS = `ws://127.0.0.1:${GAME}/ws`, LANGS = ['en', 'lv', 'ru'], SMALL = [1280, 720], LARGE = [1920, 1080];
const { sectors } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')), place = (id) => sectors.find((s) => s.id === id);
rmSync(o.out, { recursive: true, force: true });
mkdirSync(o.out, { recursive: true });
const data = mkdtempSync(join(tmpdir(), 'k16-commander-')), file = join(data, 'war.json'), log = openSync(join(o.out, 'server.log'), 'w'), t0 = performance.now();
const say = (...a) => console.log(`${((performance.now() - t0) / 1000).toFixed(1).padStart(6)} s `, ...a);
let bad = 0, srv = null, page = null, web = null, pictures = 0;
const check = (ok, what) => { say(ok ? 'ok   ' : 'WRONG', what); if (!ok) bad++; };

async function up(more = {}) {
  srv = spawn(resolve(o.binary), [], { env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${GAME}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_COMMANDER: 'dispatcher', K16_HORDE: '0', K16_DATA_DIR: data, ...more }, stdio: ['ignore', log, log] });
  await Bun.sleep(700);
}
async function down() {
  if (!srv) return;
  const gone = new Promise((ok) => srv.on('exit', ok));
  srv.kill('SIGTERM');
  await Promise.race([gone, Bun.sleep(6000)]);
  srv = null;
}
/** The server stops, and its war file gets what `change` writes. */
async function orders(change) {
  await down();
  const war = JSON.parse(readFileSync(file, 'utf8'));
  change(war, war.war.t);
  war.saved = Math.floor(Date.now() / 1000);
  writeFileSync(file, JSON.stringify(war));
}
/** An attack on `id` in its warning. */
const attack = (war, t, id, source, more) => Object.assign(war.rows[id], { st: 'threatened', until: t + 90, fight: { a: 36, a0: 36, source, kind: 'assault', size: 0.2, steps: 0, ...more } });

const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const state = async () => JSON.parse(await page.eval(`(kalkune.debug('{}'), kalkune.answer)`));
const him = async () => (await state()).stats.commander;
const press = async (code, ms = 80) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); await Bun.sleep(120); };
const mouse = (type, x, y, more = {}) => page.send('Input.dispatchMouseEvent', { type, x, y, ...more });
const button = (type) => mouse(type, 640, 360, { button: 'left', clickCount: 1 });
const snap = async (name) => { const f = join(o.out, `${String(++pictures).padStart(2, '0')}-${name}.png`); await page.shot(f); return f; };
const hour = () => ask('module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"clear"}, true, false)');
async function turn(from, to, up = 1.05) {
  const [dx, dy, dz] = [to[0] - from[0], to[1] + up - from[1] - 1.6, to[2] - from[2]];
  await ask(`[player.set("yaw", ${Math.atan2(-dx, -dz)}), player.set("pitch", ${Math.atan2(dy, Math.hypot(dx, dz))})]`);
}
/** The player stands at (x, z), when its ground is there, and looks at `to`. */
async function stand(x, z, to) {
  await page.until(async () => (await state()).alive, 60000);      // the dead come back to life at another place
  await ask(`player.place(Vector3(${x}, ${to[1] + 40}, ${z}), 0.0)`);
  await page.until(async () => (await ask(`module("territory").ready_at(${x}, ${z})`)) === 'true', 60000);
  const y = Number(await ask(`module("territory").ground(${x}, ${z})`));
  await ask(`player.place(Vector3(${x}, ${y + 0.1}, ${z}), 0.0)`);
  await Bun.sleep(400);
  await turn([x, y, z], to);
  return y;
}
/** The player stands about 30 m from `p` where no wall is between him and the pack. */
async function approach(p) {
  await stand(p[0] + 4, p[2] + 14, p);      // the houses there come first
  for (const far of [30, 24, 18]) for (let i = 0; i < 12; i++) {
    const [x, z] = [p[0] + far * Math.cos(i * Math.PI / 6), p[2] + far * Math.sin(i * Math.PI / 6)], y = Number(await ask(`module("territory").ground(${x}, ${z})`));
    const free = async (a, b) => (await ask(`world.ray(Vector3(${a}), Vector3(${b}), 1).is_empty()`)) === 'true';
    if (Math.abs(y - p[1]) > 4 || !(await free([x, y + 1.6, z], [p[0], p[1] + 1.4, p[2]])) || !(await free([x, y + 30, z], [x, y + 1, z]))) continue;
    await stand(x, z, p);
    return say(`${far} m from the pack, direction ${i * 30}°`);
  }
  check(false, 'no free place near the pack');
}
async function join_(name) {
  await ask(`module("net").play("${name}", 0, {})`);
  await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 90000);
  await ask('module("weapons").set("always_active", true)');
  await ask('module("menu").resume()').catch(() => {});
  await hour();
}
async function language(l) { await ask(`module("menu")._start._choose_language("${l}")`); await Bun.sleep(700); }
/** The map in each language and size. */
async function map(name, scale, cursor) {
  await press('KeyM');
  await page.until(async () => (await ask('module("map").world_map._asked.size()')) === '0', 20000).catch(() => {});
  for (const size of [SMALL, LARGE]) {
    await page.resize(size);
    await Bun.sleep(1200);
    await ask(`module("map").world_map.set("_want", ${scale * size[1] / 720})`);
    await ask('module("map").world_map.set("_follow", false)');
    await ask(`module("map").world_map.set("_view", Vector2(${cursor}))`);
    for (const l of LANGS) {
      await language(l);
      await Bun.sleep(900);
      await snap(`${name}-${size[1]}-${l}`);
    }
  }
  await language('en');
  await page.resize(SMALL);
  await press('KeyM');
  await Bun.sleep(600);
}

async function load(size = SMALL) {
  web = serve(o.root, { port: PORT, tiles: o.tiles });
  page = await open(`http://127.0.0.1:${PORT}/?debug&server=${WS}&tiles=http://127.0.0.1:${PORT}/town`, { profile: o.profile, size });
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
}

/** The player walks to the pack on the road and shoots it: W, the left button, R. */
async function clear(p) {
  let fires = false, last = 0, lit = 0, same = '', since = 0;
  const hold = async (on) => { if (on !== fires) { fires = on; await button(on ? 'mousePressed' : 'mouseReleased'); } };
  await press('Digit1');
  for (const end = Date.now() + 150000; Date.now() < end;) {
    const s = await state();
    if (!s.stats.commander.blocks.length) { await hold(false); await page.key('KeyW', false); return true; }
    if (!s.alive) { await hold(false); await page.key('KeyW', false); await Bun.sleep(400); continue; }
    if (Math.hypot(s.at[0] - p[0], s.at[2] - p[2]) > 160) { say('he came back to life far away'); await approach(p); fires = false; continue; }
    if (Date.now() > lit) { lit = Date.now() + 5000; await hour(); }
    const near = s.stats.zombies.near, aim = near.find((z) => Math.hypot(z[3][0] - p[0], z[3][2] - p[2]) < 60) ?? near[0];
    if (!aim) { await hold(false); await turn(s.at, p); await page.key('KeyW', Math.hypot(s.at[0] - p[0], s.at[2] - p[2]) > 12); await Bun.sleep(150); continue; }
    const far = Math.hypot(aim[3][0] - s.at[0], aim[3][2] - s.at[2]);
    if (near.length !== last) { last = near.length; say(`${last} zombies, the nearest ${far.toFixed(0)} m away, health ${await ask('module("weapons").hp')}`); }
    if (same !== `${aim[0]} ${aim[4]}`) [same, since] = [`${aim[0]} ${aim[4]}`, Date.now()];
    const missed = Date.now() - since;      // it lies on the ground or behind something: lower, and nearer
    await turn(s.at, aim[3], [1.05, 0.3, 0.7][Math.floor(missed / 2500) % 3]);
    await page.key('KeyW', far > (missed > 5000 ? 8 : 28));
    await page.key('KeyS', far < 6);
    if (Number(await ask('module("weapons").ammo[module("weapons").current]')) === 0) { await hold(false); await press('KeyR'); await Bun.sleep(300); } else await hold(far < 34);
    await Bun.sleep(40);
  }
  await hold(false);
  return false;
}

async function run() {
  await up();
  await Bun.sleep(1500);
  await load();
  await orders((war, t) => {
    Object.assign(war.commander, { habits: 3, nests: [{ at: 'sidings', t }], known: ['sidings'], blocks: [{ a: 'manor', b: 'tower', until: t + 480 }] });
    attack(war, t, 'brick', 'tirgonu', { feint: true });
  });
  await up();
  await join_('Anna');
  let s = await him();
  say('welcome:', JSON.stringify(s));
  check(s.who === 'dispatcher' && s.known, 'the late page knows him and his habit');
  check(s.nests.join() === 'sidings', 'the nest');
  check(s.orders.some((r) => r[0] === 'assault' && r[2] === 'now'), 'the warning is one of his orders, and nobody calls it a feint');

  // the feint: the player stands at the strongpoint in its warning
  const brick = place('brick'), b = brick.breach[0].p;
  await stand(brick.sp.p[0] + 4, brick.sp.p[2] + 6, b);
  await Bun.sleep(3000);
  await snap('warning');
  await page.until(async () => { s = await him(); return s.orders.find((r) => r[0] === 'assault')?.[2] === 'feint'; }, 200000);
  say('the feint is known:', JSON.stringify(s));
  await Bun.sleep(1200);
  await snap('feint-known');
  await page.until(async () => (await ask('module("sectors").row("brick").st')) === 'free', 120000);
  await Bun.sleep(1000);
  await snap('feint-over');
  s = await him();
  check(s.signs.some((x) => x[0] === 'brick' && x[1] === 'feint'), 'the feint has its mark at the sector');

  // the cut road
  const [p0, p1] = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')).edges.find((e) => e.slice(0, 2).sort().join() === 'manor,tower')[2], mid = [(p0[0] + p1[0]) / 2, 0, (p0[1] + p1[1]) / 2];
  check(!s.blocks.length, 'nobody saw the cut road yet');
  await stand(mid[0] + 95, mid[2] + 5, mid);
  await page.key('KeyW', true);      // the pages get it when a player is 120 m from the pack
  await page.until(async () => (await him()).blocks.length > 0, 40000);
  await page.key('KeyW', false);
  s = await him();
  const p = s.blocks[0].slice(2, 5);
  say('the cut road:', JSON.stringify(s.blocks));
  await turn((await state()).at, [p[0], p[1], p[2] + 28], 1.2);      // at the crosshair a mark fades
  const spoken = async () => Number(await ask('module("people").page._say.get_child_count()')) === 4;      // his sign beside that of the radio
  await page.until(spoken, 22000).catch(() => {});
  check(await spoken(), 'he speaks');
  await Bun.sleep(900);
  if (await spoken()) say('the radio:', await ask('[module("people").page._say.get_child(2).text, module("people").page._say.get_child(3).text]'));
  await snap('road-radio');
  await map('map-cut', 0.42, [-150, -150]);
  await approach(p);
  await Bun.sleep(1500);
  await snap('road-pack');
  check(await clear(p), 'the player opened the road');
  await Bun.sleep(700);
  await snap('road-open');
  s = await him();
  check(s.orders.some((r) => r[0] === 'cut' && r[2] === 'open'), `its result: ${JSON.stringify(s.orders)}`);
  await map('map-open', 1.0, [-60, -330]);

  // the longest line of each language, at the place of the radio
  for (const size of [SMALL, LARGE]) {
    await page.resize(size);
    for (const l of LANGS) {
      await language(l);
      const i = LANGS.indexOf(l), all = Object.entries(JSON.parse(readFileSync(join(ROOT, 'game/menu/lang/commander_lines.json'), 'utf8'))).flatMap(([who, m]) => Object.values(m).flat().map((r) => [who, r[i]])).sort((x, y) => y[1].length - x[1].length)[0];
      const name = JSON.parse(readFileSync(join(ROOT, 'game/menu/lang/commanders.json'), 'utf8'))[all[0]].name[l];
      await ask(`module("people").page.show_line(${JSON.stringify(name)}, ${JSON.stringify(all[1])}, true, "cmd_${all[0]}")`);
      await Bun.sleep(900);
      await snap(`radio-${size[1]}-${l}`);
    }
  }
  await language('en');
  await page.resize(SMALL);

  // the link breaks, and the next warning has a boss
  await orders((war, t) => {
    war.commander.nests.push({ at: 'tirgonu', t });
    war.commander.known.push('tirgonu');
    attack(war, t, 'manor', 'sidings', { boss: true });
  });
  page.faults.length = 0;
  await Bun.sleep(1500);
  say('without the server:', await ask('module("sectors").lost_at'), JSON.stringify(await him()));
  await up();
  await join_('Anna');
  const manor = place('manor');
  await stand(manor.sp.p[0] + 4, manor.sp.p[2] + 6, manor.breach[0].p);
  await page.until(async () => (await ask('module("sectors").row("manor").fight.get("chief", false)')) === 'true', 60000);
  await Bun.sleep(700);
  for (const l of LANGS) { await language(l); await snap(`boss-${l}`); }
  check((await ask('module("hud").sector.words')).includes('босс'), 'the warning tells of the boss');
  await language('en');
}

/** A server without a commander: the warning, the map, the radio. */
async function old() {
  await up({ K16_ASSAULT: 'manor:0.2' });
  await load();
  await join_('Anna');
  const manor = place('manor');
  await stand(manor.sp.p[0] + 4, manor.sp.p[2] + 6, manor.breach[0].p);
  await Bun.sleep(8000);
  const s = await him();
  check(s.who === '' && !s.orders.length && !s.blocks.length && !s.signs.length, `nothing of him: ${JSON.stringify(s)}`);
  await snap('old-warning');
  await press('KeyM');
  await Bun.sleep(2500);
  check((await ask('module("map")._commander.visible')) === 'false', 'no card on the map');
  await snap('old-map');
  await press('KeyM');
  await Bun.sleep(60000);
  check((await ask('module("net").mode')) === 'play', 'he plays on');
}

try {
  await (o.old ? old() : run());
} catch (e) {
  bad++;
  say('WRONG', e.stack);
  await page?.shot(join(o.out, 'fault.png')).catch(() => {});
} finally {
  page?.close();
  web?.stop(true);
  await down();
  rmSync(data, { recursive: true, force: true });
  writeFileSync(join(o.out, 'log.txt'), (page?.log ?? []).map(([k, t]) => `${k} ${t}`).join('\n'));
}
if (page?.faults.length) { bad++; say(`${page.faults.length} faults of the page`); }
console.log(bad ? `FAILED: ${bad}` : 'all good');
process.exit(bad ? 1 : 0);
