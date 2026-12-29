#!/usr/bin/env bun
// The turrets with real keys and clicks against a private server of kalkune-16-server (#138 to #142): buy, place, turn, a fight, fill, repair, the menu,
// a second page, a reload of the page, a new start of the server, pick up. It writes what each side says and takes pictures: LOOK at them.
//   turrets_play.mjs --binary <k16-server> --profile <dir of agent_queue.py> [--second <another dir>] [--sector manor] [--size 0.3 (0 to 1, with :boss)] [--boss brute] [--lang lv] [--small] [--out build/turrets-play]
//   turrets_play.mjs … --old        a server without turrets: no event of the turrets goes out, and no fault shows
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, openSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { binary: { type: 'string' }, profile: { type: 'string' }, second: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/turrets-play') },
  sector: { type: 'string', default: 'manor' }, size: { type: 'string', default: '0.3' }, fight: { type: 'string', default: '170' }, boss: { type: 'string' }, lang: { type: 'string', default: 'en' }, small: { type: 'boolean' }, old: { type: 'boolean' } } });
const PORT = 5197, GAME = 8797, WS = `ws://127.0.0.1:${GAME}/ws`, WORD = 'berzs-4711', SIZE = o.small ? [1280, 720] : [1600, 900];
const { sectors } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')), sector = sectors.find((s) => s.id === o.sector);
const shops = JSON.parse(readFileSync(join(ROOT, 'game/people/shops.json'), 'utf8'));
mkdirSync(o.out, { recursive: true });
const data = mkdtempSync(join(tmpdir(), 'k16-turrets-')), log = openSync(join(o.out, 'server.log'), 'w');
let srv, bad = 0, page, two;
const say = (...a) => console.log(...a);
const fail = (words) => { bad++; say('FAULT', words); };
async function up(more = {}) {
  srv = spawn(o.binary, [], { env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${GAME}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_DATA_DIR: data, ...more }, stdio: ['ignore', log, log] });
  await Bun.sleep(1200);
}
const down = async () => { const gone = new Promise((ok) => srv.on('exit', ok)); srv.kill('SIGTERM'); await Promise.race([gone, Bun.sleep(6000)]); };
const asks = (p) => (code) => p.eval(`k16(${JSON.stringify(code)})`);
let ask;
const json = async (code, p = ask) => JSON.parse(await p(code));
let n = 0;
const snap = (name, p = page) => p.shot(join(o.out, `${String(++n).padStart(2, '0')}-${name}.png`));
const VK = { ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, Enter: 13, Escape: 27 };       // these need the name and the number too
const press = async (code, ms = 80) => {
  const key = (down) => (VK[code] ? page.send('Input.dispatchKeyEvent', { type: down ? 'rawKeyDown' : 'keyUp', code, key: code, windowsVirtualKeyCode: VK[code] }) : page.key(code, down));
  await key(true); await Bun.sleep(ms); await key(false); await Bun.sleep(80);
};
const mouse = (type, x = SIZE[0] / 2, y = SIZE[1] / 2, more = {}) => page.send('Input.dispatchMouseEvent', { type, x, y, ...more });
const me = () => json('[player.position.x, player.position.y, player.position.z]');
async function look(x, y, z) {
  const a = await me();
  await ask(`player.set("yaw", ${Math.atan2(-(x - a[0]), -(z - a[2]))})`);
  await ask(`player.set("pitch", ${Math.atan2(y - a[1] - 1.62, Math.hypot(x - a[0], z - a[2]))})`);
  await Bun.sleep(300);
}
async function stand(x, z, to, high = 0.9) {
  const y = Number(await ask(`module("territory").ground(${x}, ${z})`));
  await ask(`player.place(Vector3(${x}, ${y + 0.05}, ${z}), 0.0)`);
  await Bun.sleep(700);
  if (to) await look(to[0], Number(await ask(`module("territory").ground(${to[0]}, ${to[1]})`)) + high, to[1]);
}
const list = async (p = ask) => (await json('module("turrets").stats()', p)).list;
const stats = (p = ask) => json('module("turrets").stats()', p);
const money = async () => Number(await ask('module("weapons").money'));
/** A click on the control `title` below `path`: at its place on the screen. */
async function click(path, title) {
  const node = `${path}.find_child("${title}", true, false)`;
  const at = JSON.parse((await ask(`[${node}.get_global_transform_with_canvas() * (${node}.size / 2.0), ${node}.get_viewport().get_visible_rect().size]`)).replaceAll('(', '[').replaceAll(')', ']'));
  const [x, y] = [at[0][0] / at[1][0] * SIZE[0], at[0][1] / at[1][1] * SIZE[1]];
  await mouse('mouseMoved', x, y);
  await page.click(x, y);
  await Bun.sleep(500);
}
async function enter(p, name, access) {
  const a = asks(p);
  await p.until(() => p.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await a(`module("net").play("${name}", ${name === 'Anna' ? 0 : 1}, ${JSON.stringify(access)})`);
  await p.until(async () => (await a('module("net").mode')) === 'play' && Number(await a('module("net").my_id')) > 0, 90000);
  await a('module("weapons").set("always_active", true)');      // no pointer lock without a window
  await a('module("menu").resume()').catch(() => {});
  await Bun.sleep(2500);
  return a;
}

async function run() {
  // the profile of the player with money: a first visit makes it, then the file gets the money
  await up({ K16_FRONT: '1' });
  const server = serve(o.root, { port: PORT });
  try {
    page = await open(`http://127.0.0.1:${PORT}/?debug&server=${WS}`, { profile: o.profile, size: SIZE });
    ask = await enter(page, 'Anna', { pass: WORD });
    await Bun.sleep(2500);
    await down();
    const file = join(data, 'profiles.json');
    if (!existsSync(file)) throw new Error('the server wrote no profile');
    const all = JSON.parse(readFileSync(file, 'utf8')), one = Object.values(all.players)[0];
    say('the profile:', one?.name, 'purse', JSON.stringify(one?.purse));
    one.purse = { ...(one.purse ?? {}), money: 9000 };
    writeFileSync(file, JSON.stringify(all));
    await up({ K16_ASSAULT: `${o.sector}:${o.size}`, ...(o.boss && { K16_BOSSES: o.boss }) });
    await page.eval(`localStorage.setItem('k16.lang', '${o.lang}')`);
    page.log.length = 0;
    await page.send('Page.reload');
    await Bun.sleep(1500);
    ask = await enter(page, 'Anna', { pass: WORD });
    say('welcome: turrets', (await stats()).on, 'money', await money());

    // the dealer
    const shop = shops[1], c = [shop.x + 1.1 * Math.sin(shop.yaw) * -1, shop.z - 1.1 * Math.cos(shop.yaw)];
    await stand(shop.x - 2.6 * Math.sin(shop.yaw), shop.z - 2.6 * Math.cos(shop.yaw), c, 1.1);
    await page.until(async () => (await ask('module("hud").hint_text')).length > 3, 30000).catch(() => {});
    say('at the counter:', await ask('module("hud").hint_text'));
    await press('KeyF');
    await Bun.sleep(1500);
    await ask('module("people").shop_page._scroll.set("scroll_vertical", 5000)');
    await Bun.sleep(400);
    for (const id of ['tur_mg', 'tur_sg']) {
      await click('module("people").shop_page._root', `item_${id}`);
      if (id === 'tur_mg') await snap('dealer');
      await click('module("people").shop_page._root', 'buy');
      await Bun.sleep(700);
      say(`bought ${id}: money`, await money(), 'stock', JSON.stringify((await stats()).stock));
    }
    if ((await stats()).stock.length !== 2) fail('the dealer sold no two turrets');
    await snap('dealer-after');
    await press('Escape');
    await Bun.sleep(600);

    // the place: beside the strongpoint, toward the breach
    const { p: sp } = sector.sp, breach = sector.breach.map((b) => (Array.isArray(b) ? b : b.p)), placed = [];
    for (const [i, digit] of ['Digit6', 'Digit5'].entries()) {
      const b = breach[0], d = Math.hypot(b[0] - sp[0], b[2] - sp[2]), way = [(b[0] - sp[0]) / d, (b[2] - sp[2]) / d];
      let done = false;
      for (const [far, aside] of [[9, 0], [12, 3], [7, -4], [15, 0], [11, 7], [18, -5], [5, 6]]) {
        const at = [sp[0] + way[0] * far - way[1] * aside, sp[2] + way[1] * far + way[0] * aside];
        await stand(...at);
        await look(at[0] + way[0] * 2, (await me())[1], at[1] + way[1] * 2);
        await press('KeyY');
        await Bun.sleep(500);
        if (!i && far === 9) await snap('wheel');
        await press(digit);
        await Bun.sleep(900);
        const why = await ask('module("works").builder.why');
        say(`place ${i} at ${at.map((v) => v.toFixed(1))}:`, why || 'good');
        await snap(why ? `plan-bad-${why}` : 'plan');
        if (why) { await press('KeyY'); continue; }
        const yaw = Number(await ask('module("works").builder.pose.basis.get_euler().y'));
        await mouse('mouseWheel', undefined, undefined, { deltaX: 0, deltaY: -120 });
        await Bun.sleep(400);
        await mouse('mouseWheel', undefined, undefined, { deltaX: 0, deltaY: 120 });
        await Bun.sleep(400);
        say('the wheel turned it and back:', (Number(await ask('module("works").builder.pose.basis.get_euler().y')) - yaw).toFixed(3));
        const had = (await list()).length, from = Date.now();
        await page.click();
        await page.until(async () => (await list()).length > had, 5000).catch(() => {});
        const row = (await list()).at(-1);
        if (!row) { say('refused:', await ask('module("works").builder.why')); await press('KeyY'); continue; }
        await Bun.sleep(1300);
        await snap('building');
        await page.until(async () => (await list()).find((t) => t.id === row.id)?.st !== 'building', 9000);
        say(`stands after ${((Date.now() - from) / 1000).toFixed(1)} s:`, JSON.stringify((await list()).find((t) => t.id === row.id)));
        placed.push(row.id);
        await snap('stands');
        done = true;
        break;
      }
      if (!done) fail(`no place for turret ${i}`);
    }
    const [mg] = placed, it = async (id = mg, p = ask) => (await list(p)).find((t) => t.id === id);

    // another direction, by the menu
    const go = async (id) => { const t = await it(id), a = Math.PI + t.yaw; await stand(t.p[0] - Math.sin(a) * 1.5, t.p[2] - Math.cos(a) * 1.5, [t.p[0], t.p[2]], 0.95); };
    await go(mg);
    say('at the turret:', await ask('module("hud").hint_text'));
    await snap('hint');
    await press('KeyF', 90);
    await Bun.sleep(500);
    await snap('menu');
    if ((await ask('module("turrets").page.visible')) !== 'true') fail('a short press opens no menu');
    // the keyboard alone: the arrows go to the name, Enter, letters, Enter
    const focus = () => ask('get_viewport().gui_get_focus_owner().name').catch(() => '?');
    const walk = async (to) => { const way = []; for (const key of to === 'name' ? ['', 'ArrowDown', 'ArrowDown', 'ArrowLeft', 'ArrowLeft', 'ArrowLeft'] : ['', 'ArrowRight', 'ArrowRight']) { if (key) await press(key); const at = await focus(); if (at === to) return true; way.push(at); } say('  the way:', way.join(' > ')); return false; };
    await ask('module("weapons").set("always_active", false)');      // the free mouse of the menu: the wheel and the clicks are not for the gun
    say('the keyboard comes to the name:', await walk('name'));
    await press('Enter');
    await Bun.sleep(300);
    for (const l of 'Berta') await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key: l, text: l, code: `Key${l.toUpperCase()}` }).then(() => page.send('Input.dispatchKeyEvent', { type: 'keyUp', key: l, code: `Key${l.toUpperCase()}` }));
    await press('Enter');
    await Bun.sleep(700);
    say('its name:', (await it()).name);
    if ((await it()).name !== 'Berta') fail('the name did not come back');
    const before = (await it()).yaw;
    say('the keyboard comes to "turn":', await walk('turn'));
    await ask('module("weapons").set("always_active", true)');
    await press('Enter');
    await Bun.sleep(900);
    await mouse('mouseWheel', undefined, undefined, { deltaX: 0, deltaY: -120 });
    await Bun.sleep(700);
    await snap('turn');
    await page.click();
    await Bun.sleep(1900);
    say('turned by', ((await it()).yaw - before).toFixed(3), 'rad');
    if (Math.abs((await it()).yaw - before) < 0.1) fail('it did not turn');

    if (o.fight === '0') {
      // a wreck from the file of the server stands again by the held key
      await down();
      const file2 = join(data, 'turrets.json'), kept = JSON.parse(readFileSync(file2, 'utf8'));
      Object.assign(kept.placed.find((t) => t.id === mg), { hp: 0, n: 0, dead: Math.floor(Date.now() / 1000) });
      writeFileSync(file2, JSON.stringify(kept));
      await up();
      page.log.length = 0;
      await page.send('Page.reload');
      await Bun.sleep(1500);
      ask = await enter(page, 'Anna', { pass: WORD });
      say('a wreck:', JSON.stringify((await it())?.st));
      await go(mg);
      say('hint:', await ask('module("hud").hint_text'), '| money', await money());
      await snap('wreck');
      await page.key('KeyF', true);
      await Bun.sleep(3000);
      await snap('rebuild');
      await Bun.sleep(3800);
      await page.key('KeyF', false);
      await Bun.sleep(1000);
      await snap('rebuilt');
      say('after the work:', JSON.stringify(await it()), 'money', await money());
      if ((await it())?.st === 'wreck') fail('it is a wreck still');
      return;
    }

    // the fight
    const began = Date.now(), seen = new Set(), from = await list();
    const t0 = await it();
    await stand(t0.p[0] + Math.sin(t0.yaw) * 4.5 + 1.5, t0.p[2] + Math.cos(t0.yaw) * 4.5, [t0.p[0] - Math.sin(t0.yaw) * 20, t0.p[2] - Math.cos(t0.yaw) * 20], 1);
    for (let i = 0; Date.now() - began < Number(o.fight) * 1000; i++) {
      await Bun.sleep(700);
      const s = await stats(), z = await json('module("zombies").stats()').catch(() => ({}));
      const aims = s.list.filter((t) => t.target).length;
      if (aims && !seen.has('aims')) { seen.add('aims'); await snap('fight-aims'); }
      if (s.fired > 6 && !seen.has('fire')) { seen.add('fire'); for (let k = 0; k < 4; k++) { await snap('fight-fire'); await Bun.sleep(180); } }
      for (const t of s.list) if (!seen.has(t.st + t.k)) { seen.add(t.st + t.k); if (t.st !== 'scan') { say('state', t.k, t.st); await snap(`fight-${t.st}`); } }
      if (i % 12 === 0) say(((Date.now() - began) / 1000).toFixed(0).padStart(4), 's zombies', z.zombies ?? '?', 'fired', s.fired, JSON.stringify(s.list.map((t) => [t.k, t.st, t.n, t.hp, t.kills, t.target])), 'hp', await ask('module("weapons").hp'));
      if (i === 60) await snap('fight-later');
      if (s.list.some((t) => t.hp < 200 * (1 + (t.k === 0)) && t.st !== 'wreck') && !seen.has('hurt')) { seen.add('hurt'); await snap('fight-hurt'); }
    }
    const after = await stats();
    say('after the fight:', JSON.stringify(after.list), 'fired', after.fired);
    if (!after.list.some((t, i) => t.kills > 0 || t.n < from[i]?.n)) fail('no turret fired');

    // the second page
    if (o.second) {
      two = await open(`http://127.0.0.1:${PORT}/?debug&server=${WS}`, { profile: o.second, size: SIZE });
      const ask2 = await enter(two, 'Bruno', {});
      const t = await it();
      await ask2(`player.place(Vector3(${t.p[0] + 2}, ${t.p[1] + 0.1}, ${t.p[2] + 2.5}), 0.6)`);
      await Bun.sleep(6000);
      const [a, b] = [await list(), await list(ask2)];
      const row = (t) => [t.id, t.k, t.own, t.name, t.p.map((v) => v.toFixed(2)).join(), t.yaw, t.st, t.hp, t.n, t.box, t.mode, t.kills].join(' ');
      say('page 1:', a.map(row).join(' | '));
      say('page 2:', b.map(row).join(' | '));
      if (a.map(row).join() !== b.map(row).join()) fail('the pages differ');
      await snap('second-page', two);
      const heads = [(await list()).map((t) => t.turn), (await list(ask2)).map((t) => t.turn)];
      say('the heads of both pages:', JSON.stringify(heads));
      two.close(); two = null;
    }

    // fill and repair by the held key
    for (const id of placed) {
      const t = await it(id);
      if (!t || t.st === 'wreck') { say('turret', id, 'is a wreck or gone'); }
      if (!t) continue;
      if ((await ask('module("weapons").alive')) !== 'true') await page.until(async () => (await ask('module("weapons").alive')) === 'true', 20000);
      await go(id);
      const had = await money();
      say('hint:', await ask('module("hud").hint_text'), '| money', had);
      await page.key('KeyF', true);
      await Bun.sleep(1500);
      await snap('hands');
      await Bun.sleep(t.st === 'wreck' ? 5300 : 2100);
      await page.key('KeyF', false);
      await Bun.sleep(900);
      const now = await it(id);
      say(`filled: ${t.st} ${t.n} rounds, ${t.hp} health -> ${now?.st} ${now?.n}, ${now?.hp}; money ${had} -> ${await money()}`);
      if (now && now.n === t.n && now.hp === t.hp && (t.n < 150 && t.k === 1)) fail('the held key did nothing');
    }
    await press('KeyM');
    await Bun.sleep(1500);
    await snap('map');
    await press('KeyM');

    // a reload of the page, then a new start of the server
    const kept = (await list()).map((t) => [t.id, t.k, t.own, t.name, t.n, t.box, t.hp, t.mode]);
    page.log.length = 0;
    await page.send('Page.reload');
    await Bun.sleep(1500);
    ask = await enter(page, 'Anna', { pass: WORD });
    say('after a reload:', JSON.stringify((await list()).map((t) => [t.id, t.k, t.own, t.name, t.n, t.box, t.hp, t.mode])), 'me', (await list()).map((t) => t.me).join());
    if (JSON.stringify(kept.map((r) => r.slice(0, 4))) !== JSON.stringify((await list()).map((t) => [t.id, t.k, t.own, t.name]))) fail('the reload lost something');
    await down();
    await Bun.sleep(1500);
    say('without the server:', (await stats()).on, (await list()).length, 'turrets');
    await up();
    page.log.length = 0;
    await page.send('Page.reload');
    await Bun.sleep(1500);
    ask = await enter(page, 'Anna', { pass: WORD });
    say('after a new start of the server:', JSON.stringify((await list()).map((t) => [t.id, t.k, t.own, t.name, t.n, t.box, t.hp, t.mode])));

    // pick up, by the menu
    const last = (await list()).find((t) => t.st !== 'wreck' && t.me);
    if (last) {
      await go(last.id);
      await Bun.sleep(5500);
      await press('KeyF', 90);
      await Bun.sleep(400);
      await click('module("turrets").page._root', 'take');
      await Bun.sleep(700);
      await snap('pick-up');
      await Bun.sleep(2500);
      const s = await stats();
      say('picked up:', s.list.length, 'in the world, stock', JSON.stringify(s.stock));
      if (s.list.some((t) => t.id === last.id)) fail('it is still there');
    } else say('no turret left to pick up');
  } finally { page?.close(); two?.close(); server.stop(true); }
}

/** A server without turrets. */
async function old() {
  await up({ K16_ASSAULT: `${o.sector}:0.1` });
  const server = serve(o.root, { port: PORT });
  try {
    page = await open(`http://127.0.0.1:${PORT}/?debug&server=${WS}`, { profile: o.profile, size: SIZE });
    await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
    ask = await enter(page, 'Anna', {});
    const { p: sp } = sector.sp;
    await stand(sp[0], sp[2] + 3);
    await press('KeyY');
    await Bun.sleep(600);
    await snap('old-wheel');
    say('sectors of the wheel:', await ask('module("works").builder.wheel.count()'));
    await press('KeyY');
    await Bun.sleep(45000);
    const s = await stats();
    say('turrets on:', s.on, '| the link is', await ask('module("net").mode'), 'after 45 s | zombies', (await ask('module("zombies").all.size()')));
    if (s.on || (await ask('module("net").mode')) !== 'play') fail('a server without turrets');
  } finally { page?.close(); server.stop(true); }
}
try {
  await (o.old ? old() : run());
} finally {
  srv?.kill();
  page?.close();
  two?.close();
  rmSync(data, { recursive: true, force: true });
  const faults = (page?.log ?? []).filter(([, t]) => /^(SCRIPT )?ERROR|shader:/i.test(t));
  for (const [, text] of faults.slice(0, 8)) { bad++; say(text.slice(0, 400)); }
  writeFileSync(join(o.out, 'log.txt'), (page?.log ?? []).map(([k, t]) => `${k} ${t}`).join('\n'));
}
say(bad ? `FAILED: ${bad}` : 'all of it worked');
process.exit(bad ? 1 : 0);
