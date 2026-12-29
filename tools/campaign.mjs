#!/usr/bin/env bun
// The end of a war (#162) in the web build, with real keys and clicks against a private server of kalkune-16-server: the map before the last gate, the flare, the
// counter attack, the source, the victory with its flares, the record, the peace, the next war. Also the journal and the command post (#161). LOOK at the pictures.
//   campaign.mjs --binary <k16-server> --profile <dir of agent_queue.py> --tiles <dir of the streamed files> [--root build/web] [--out build/campaign]
//   campaign.mjs … --look         no operation: the maps with the journal, the page of the records and the menu in three languages and two sizes
//   campaign.mjs … --lose         he leaves the gate in the counter attack: only the gate falls
//   campaign.mjs … --old          a server without a campaign: no fault, and nothing of it shows
// The war file of the server is near its end before the player joins. The tool turns the view, because a browser without a window has no mouse lock.
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, openSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { binary: { type: 'string' }, profile: { type: 'string' }, tiles: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/campaign') },
  look: { type: 'boolean' }, lose: { type: 'boolean' }, old: { type: 'boolean' } } });
const PORT = 5213, GAME = 8813, WS = `ws://127.0.0.1:${GAME}/ws`, LANGS = ['en', 'lv', 'ru'], SMALL = [1280, 720], LARGE = [1920, 1080];
const { sectors } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')), place = (id) => sectors.find((s) => s.id === id);
rmSync(o.out, { recursive: true, force: true });
mkdirSync(o.out, { recursive: true });
const data = mkdtempSync(join(tmpdir(), 'k16-campaign-')), file = join(data, 'war.json'), log = openSync(join(o.out, 'server.log'), 'w'), t0 = performance.now();
const say = (...a) => console.log(`${((performance.now() - t0) / 1000).toFixed(1).padStart(6)} s `, ...a);
let bad = 0, srv = null, page = null, web = null, pictures = 0;
const check = (ok, what) => { say(ok ? 'ok   ' : 'WRONG', what); if (!ok) bad++; };

async function up(more = {}) {
  srv = spawn(resolve(o.binary), [], { env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${GAME}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_COMMANDER: 'forester', K16_HORDE: '0', K16_BOSSES: 'none', K16_DATA_DIR: data, ...more }, stdio: ['ignore', log, log] });
  await Bun.sleep(900);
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
const RECORDS = [
  { n: 1, won: false, start: 1796000000, end: 1796900000, play: 61000, gate: null, tries: 0, freed: 14, lost: 22, held: 12, saved: 6, dead: 19, commanders: 1, long: { sec: 'manor', s: 610 }, who: ['Anna', 'Jānis'], people: [{ en: 'Marta', lv: 'Marta', ru: 'Марта' }] },
  { n: 2, won: true, start: 1796900000, end: 1797900000, since: 1797000000, play: 132000, gate: 'ziedoni', tries: 1, freed: 37, lost: 11, held: 58, saved: 21, dead: 14, commanders: 4, long: { sec: 'brick', s: 1340 }, who: ['Anna', 'SuperEdgar', 'Jānis', 'Bruno', 'Līga'],
    people: [['Marta', 'Marta', 'Марта'], ['Ivars', 'Ivars', 'Иварс'], ['Teresa', 'Terēze', 'Тереза'], ['Kazimierz', 'Kazimirs', 'Казимир'], ['Danuta', 'Danuta', 'Данута'], ['Olga', 'Olga', 'Ольга']].map(([en, lv, ru]) => ({ en, lv, ru })) }];
/** All sectors but `held` are free and kept long enough to be safe land. */
function nearly(war, held) {
  for (const s of sectors) {
    const free = !held.includes(s.id);
    Object.assign(war.rows[s.id], free ? { st: 'free', strength: 0, people: 60, wall: 0, works: 30, until: 0, fight: null, kept: 80 * 3600 } : { st: 'held', strength: 60, people: 0, wall: 0, works: 0, until: 0, fight: null, kept: 0 });
  }
  war.war.n = 3;
  war.war.wars = RECORDS;
  war.war.wait = 1e5;
}

const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const state = async () => JSON.parse(await page.eval(`(kalkune.debug('{}'), kalkune.answer)`));
const it = async () => (await state()).stats.campaign;
const stage = async (s = null) => (s ?? await state()).stats.sectors.stages.find((x) => x[0] === gate)?.[1];
const press = async (code, ms = 80) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); await Bun.sleep(120); };
const button = (type) => page.send('Input.dispatchMouseEvent', { type, x: 640, y: 360, button: 'left', clickCount: 1 });
const snap = async (name) => { const f = join(o.out, `${String(++pictures).padStart(2, '0')}-${name}.png`); await page.shot(f); say(`${name}, memory ${await memory()} MB`); };
let gate = '', time = 21.3;
const memory = async () => { const [m, objects, texture, buffer] = JSON.parse(await ask('[Performance.get_monitor(3), Performance.get_monitor(6), Performance.get_monitor(15), Performance.get_monitor(16)]')); return `${Math.round(m / 1048576)} MB, ${objects} objects, ${Math.round(texture / 1048576)} + ${Math.round(buffer / 1048576)}`; };
const hour = () => ask(`module("environment").set_env({"hour":${time},"rate":0.0,"weather":"clear"}, true, false)`);
async function turn(from, to, up = 1.05) {
  const [dx, dy, dz] = [to[0] - from[0], to[1] + up - from[1] - 1.6, to[2] - from[2]];
  await ask(`[player.set("yaw", ${Math.atan2(-dx, -dz)}), player.set("pitch", ${Math.atan2(dy, Math.hypot(dx, dz))})]`);
}
async function stand(x, z, to) {
  await page.until(async () => (await state()).alive, 60000);
  await ask(`player.place(Vector3(${x}, ${to[1] + 40}, ${z}), 0.0)`);
  await page.until(async () => (await ask(`module("territory").ready_at(${x}, ${z})`)) === 'true', 60000);
  const y = Number(await ask(`module("territory").ground(${x}, ${z})`));
  await ask(`player.place(Vector3(${x}, ${y + 0.1}, ${z}), 0.0)`);
  await Bun.sleep(400);
  await turn([x, y, z], to);
  return y;
}
async function enter(name) {
  await ask(`module("net").play("${name}", 0, {})`);
  await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 90000);
  await ask('module("weapons").set("always_active", true)');
  await ask('module("menu").resume()').catch(() => {});
  await hour();
}
async function language(l) { await ask(`module("menu")._start._choose_language("${l}")`); await Bun.sleep(700); }
async function map(name, scale, middle, sizes = [SMALL, LARGE], langs = LANGS) {
  await press('KeyM');
  await page.until(async () => (await ask('module("map").world_map._asked.size()')) === '0', 20000).catch(() => {});
  for (const size of sizes) {
    await page.resize(size);
    await Bun.sleep(900);
    await ask(`module("map").world_map.set("_want", ${scale * size[1] / 720})`);
    await ask('module("map").world_map.set("_follow", false)');
    await ask(`module("map").world_map.set("_view", Vector2(${middle}))`);
    for (const l of langs) { await language(l); await Bun.sleep(700); await snap(`${name}-${size[1]}-${l}`); }
  }
  await language('en');
  await page.resize(SMALL);
  await press('KeyM');
  await Bun.sleep(500);
}
async function load() {
  web = serve(o.root, { port: PORT, tiles: o.tiles });
  page = await open(`http://127.0.0.1:${PORT}/?debug&server=${WS}&tiles=http://127.0.0.1:${PORT}/town`, { profile: o.profile, size: SMALL });
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
}

/** Where the last zombies are: a last one that nobody can reach stops the counter attack. */
async function last(s) {
  for (const id of JSON.parse(await ask('module("zombies").all.keys()'))) {
    const z = `module("zombies").all[${id}]`, folk = s.stats.folk.folk.map((n) => n[3]);
    const [k, mode, x, y, z_, hp, own, tgt, climbs] = JSON.parse(await ask(`[${z}.k, ${z}.mode, ${z}.draw.x, ${z}.draw.y, ${z}.draw.z, ${z}.hp, ${z}.own, ${z}.target, int(${z}.climb != null)]`));
    const to = (p) => Math.hypot(p[0] - x, p[2] - z_).toFixed(1);
    say(`  zombie ${id}: kind ${k}, mode ${mode}, at ${[x, y, z_].map((v) => v.toFixed(1))}, hp ${hp}, own ${own}, target ${tgt}, climbs ${climbs}; ${to(s.at)} m from him, ${folk.map(to).sort((a, b) => a - b)[0]} m from the squad`);
  }
}

/** The player holds the strongpoint: he shoots with the mouse, reloads with R. */
async function fight(until, ms, sp = place(gate).sp.p, area = 60) {
  let fires = false, lit = 0, same = '', since = 0, left = -1, moved = 0, deaths = 0, was = true, shot = 0;
  const hold = async (on) => { if (on !== fires) { fires = on; await button(on ? 'mousePressed' : 'mouseReleased'); } };
  await press('Digit1');
  for (const end = Date.now() + ms; Date.now() < end;) {
    const s = await state(), g = await stage(s);
    if (await until(g, s)) { await hold(false); return true; }
    if (was && !s.alive) say(`he died (${++deaths}), lives ${g?.lives}`);
    was = s.alive;
    if (!s.alive) { await hold(false); await Bun.sleep(400); continue; }
    if (Math.hypot(s.at[0] - sp[0], s.at[2] - sp[2]) > area) { await stand(sp[0] + 3, sp[2] + 3, sp); continue; }
    if (Date.now() > lit) { lit = Date.now() + 5000; await hour(); say(`stage ${g?.n}, zombies ${g?.zombies}, lives ${g?.lives}, health ${await ask('module("weapons").hp')}, memory ${await memory()} MB`); if (s.stats.zombies.zombies < 5) await last(s); }
    const aim = s.stats.zombies.near[0];
    // the same number for 45 s: he goes to the nearest one, as a player does who hears it behind a house
    if (g && g.zombies !== left) [left, moved] = [g.zombies, Date.now()];
    if (aim && Date.now() - moved > 45000) {
      moved = Date.now();
      say(`he goes to it: ${JSON.stringify(aim)}, he is at ${s.at.map((v) => v.toFixed(1))}, ${s.stats.zombies.near.length} near`);
      await hold(false);
      await snap('to-it');
      await stand(aim[3][0] + 3, aim[3][2] + 1, aim[3]);
      continue;
    }
    if (!aim) { if (Date.now() - moved > 20000) { moved = Date.now(); say('no zombie is near'); } await hold(false); await Bun.sleep(150); continue; }
    const far = Math.hypot(aim[3][0] - s.at[0], aim[3][2] - s.at[2]);
    if (same !== `${aim[0]} ${aim[4]}`) [same, since] = [`${aim[0]} ${aim[4]}`, Date.now()];
    await turn(s.at, aim[3], [1.05, 0.3, 0.7][Math.floor((Date.now() - since) / 2000) % 3]);
    await page.key('KeyS', far < 5);
    if (Number(await ask('module("weapons").ammo[module("weapons").current]')) === 0) { await hold(false); await press('KeyR'); await Bun.sleep(300); } else await hold(far < 45);
    if (shot++ === 40) await snap('fight');
    await Bun.sleep(35);
  }
  await hold(false);
  return false;
}

async function run() {
  await up();
  await Bun.sleep(1200);
  await load();
  await orders((war, t) => {
    nearly(war, ['lielaa', 'jeruzaleme', 'aptiekas', 'martas']);
    Object.assign(war.commander, { habits: 3, clues: [{ what: 'probe', at: 'birk', t: 5 }, { what: 'nest', at: 'bisu', t: 6 }],
      saw: [{ at: 'manor', t, by: 'probe', seen: 'weak' }, { at: 'brick', t, by: 'sound', decoy: true }, { at: 'birk', t, by: 'fight', seen: 'strong' }] });
  });
  await up();
  await enter('Anna');
  await page.until(async () => (await it()).st === 'open', 60000);
  let s = await it();
  gate = s.gate;
  say('the campaign:', JSON.stringify(s), JSON.stringify((await state()).stats.commander));
  check(s.safe >= 23 && s.need === 23, 'the safe land');
  await Bun.sleep(900);
  await snap('open');
  if (o.look) { await map('map-open', 0.2, [-900, 300]); return pages(); }

  const sp = place(gate).sp.p, source = place(gate).breach[0].p;
  await stand(sp[0] + 3, sp[2] + 2, source);
  await page.until(async () => (await stage())?.n === 3, 60000);
  await Bun.sleep(700);
  await snap('at-the-gate');
  say('the hint:', await ask('module("hud").hint_text'));
  await page.key('KeyF', true);
  await page.until(async () => (await it()).st === 'runs', 12000);
  await page.key('KeyF', false);
  await Bun.sleep(1500);
  await snap('the-flare');
  await press('KeyF');      // he needs no more time
  check(await fight((g) => g?.n === 4, 40000), 'the counter attack');
  if (o.lose) {
    const before = (await it()).safe;
    await stand(sp[0] - 420, sp[2], sp);
    await page.until(async () => (await it()).st !== 'runs', 200000);
    await Bun.sleep(900);
    await snap('lost');
    s = await it();
    check(s.st === 'shut' && s.gate === gate && s.safe >= before - 2, `only the gate fell: ${JSON.stringify(s)}`);
    await map('map-lost', 0.2, [-900, 300]);
    return;
  }
  check(await fight(async (g) => g?.n === 2 || (await it()).st !== 'runs', 300000) && (await stage())?.n === 2, 'the counter attack is dead, the source is open');
  await snap('source');
  // the use key shuts the hole, 12 s in all, and the work stays: he shoots from 14 m, and goes to the hole when nobody is near
  const k = 14 / Math.hypot(sp[0] - source[0], sp[2] - source[2]), post = [source[0] + (sp[0] - source[0]) * k, source[1], source[2] + (sp[2] - source[2]) * k];
  const near = (x, m) => x.stats.zombies.near.some((z) => Math.hypot(z[3][0] - source[0], z[3][2] - source[2]) < m);
  for (const end = Date.now() + 250000; Date.now() < end && (await it()).st === 'runs';) {
    await stand(post[0], post[2], source);
    let quiet = 0;
    await fight(async (_g, x) => { if (near(x, 30)) quiet = 0; else quiet ||= Date.now(); return quiet && Date.now() - quiet > 1200 || (await it()).st !== 'runs'; }, 60000, post, 25);
    if (!(await state()).alive || (await it()).st !== 'runs') continue;
    await stand(source[0] + 1.2, source[2] + 1, source);
    await page.key('KeyF', true);
    for (let x = await state(), n = 0; x.alive && !near(x, 6) && (await it()).st === 'runs' && n < 80; n++, x = await state()) { await Bun.sleep(200); if (n === 8) await snap('shutting'); }
    await page.key('KeyF', false);
    say('the work:', await ask('module("hud").hint_text'));
  }
  s = await it();
  check(s.st === 'won', `the war is won: ${JSON.stringify(s)}`);
  for (const wait of [600, 2200, 2500, 3000]) { await Bun.sleep(wait); await snap('victory'); }
  await page.until(async () => (await ask('module("menu").open_page')) === 'wars', 60000).catch(() => {});
  check((await ask('module("menu").open_page')) === 'wars', 'the record opens by itself');
  await Bun.sleep(1200);
  await snap('record');
  await press('Escape');
  await Bun.sleep(700);
  check((await ask('module("menu").open_page')) === '', 'Esc: back in the game');
  await map('map-peace', 0.2, [-900, 300], [SMALL], ['en', 'ru']);

  // the peace is over: the next war
  await orders((war, t) => { war.war.won = t; war.war.peace = t; });
  page.faults.length = 0;
  await up({ K16_COMMANDER: undefined });
  await enter('Anna');
  await page.until(async () => (await it()).st === 'war', 30000);
  await Bun.sleep(700);
  await snap('next-war');
  s = await it();
  check(s.st === 'war' && s.wars === 3, `the next war: ${JSON.stringify(s)}`);
}

/** The page of the records and the list of the menu. */
async function pages() {
  // a made victory: only its picture. `campaign.mjs` without --look plays a real one
  await ask('module("campaign").take({"t": "campaign", "task": "final", "safe": 25, "need": 23, "st": "won", "left": 7200, "why": "won"})');
  for (const wait of [1200, 2500, 2500, 2500]) { await Bun.sleep(wait); await snap('victory'); }
  await ask('module("campaign")._stop()');
  for (const size of [SMALL, LARGE]) {
    await page.resize(size);
    for (const l of LANGS) {
      await language(l);
      await ask('module("menu").pause("wars")');
      await Bun.sleep(1200);
      await snap(`record-${size[1]}-${l}`);
      if (l === 'en') { await ask('module("menu")._wars.choose(1)'); await Bun.sleep(500); await snap(`record-lost-${size[1]}`); }
      await ask('module("menu").show_page("menu")');
      await Bun.sleep(500);
      if (size === SMALL) await snap(`menu-${l}`);
      await ask('module("menu").resume()');
      await ask('module("menu")._show_game()').catch(() => {});
    }
  }
}

async function old() {
  await up();
  await load();
  await enter('Anna');
  await Bun.sleep(4000);
  check((await it()).st === '', 'nothing of a campaign');
  await press('KeyM');
  await Bun.sleep(2000);
  check((await ask('[module("map")._campaign.visible, module("map")._journal.visible]')) === '[false, false]', 'no card of it on the map');
  await snap('old-map');
  await press('KeyM');
  await Bun.sleep(30000);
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
