#!/usr/bin/env bun
// Run once per mode through agent_queue.py run chrome. Build the matching
// server with cargo build --locked --features specialists first.
// bun tools/specialist_play.mjs <server checkout> normal|unselected|preview|encounter
import { strict as assert } from 'node:assert';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdirSync } from 'node:fs';
import { createServer } from 'node:net';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { open, serve } from './page.mjs';
import { sources } from '../web/src/specialists.js';

const [server, mode] = process.argv.slice(2);
const profile = process.env.AQ_PROFILE;
if (!server || !profile || !['normal', 'unselected', 'preview', 'encounter'].includes(mode))
  throw Error('Run under agent_queue.py run chrome with server directory and normal|unselected|preview|encounter');
const build = fileURLToPath(new URL('../build/', import.meta.url));
const enabled = mode === 'preview' || mode === 'encounter';
const out = join(build, 'siege-check', mode);
mkdirSync(out, { recursive: true });

const free = createServer().listen(0, '127.0.0.1');
await once(free, 'listening');
const addr = '127.0.0.1:' + free.address().port;
await new Promise(resolve => free.close(resolve));
const site = serve(join(build, mode === 'normal' ? 'web' : 'specialists'));
const origin = 'http://127.0.0.1:' + site.port;
const socket = 'ws://' + addr + '/ws';
const app = spawn(resolve(server, 'target/debug/k16-server'), [], {
  cwd: resolve(server), stdio: ['ignore', 'ignore', 'inherit'], env: {
    PATH: process.env.PATH, K16_ADDR: addr, K16_ORIGINS: origin, K16_ROOMS: '0',
    K16_SPECIALISTS: enabled ? '1' : '0', K16_SIEGE_FAST: '1',
  },
});
const started = performance.now();
const log = (...args) => console.log(mode, ((performance.now() - started) / 1000).toFixed(1), ...args);

// Pick a clear spot near the actual field arrival. The only input here
// is player placement on an isolated local page. The AI and the server
// must produce the attack, release, cloud and loss of health unaided.
async function encounter(ask, page, actor, group) {
  const pos = async () => (await ask(actor + '.draw')).slice(1, -1).split(',').map(Number);
  const clouds = group + '._specialists.clouds';
  const health = 'module("weapons").hp';
  const hp = Number(await ask(health));
  assert.ok(hp > 0);
  // A nearby walker can hit at the same time. Match the server's own
  // five-point damage event to its cloud instead of counting every HP lost.
  let release;
  const ticks = [];
  page.onText = (message, time) => {
    const event = JSON.parse(message);
    if (event.t === 'zfumes') release = time;
    if (event.t === 'hurt' && event.by === 0 && event.dmg === 5 && release !== undefined)
      ticks.push(time - release);
  };
  let placed = false;
  for (let i = 0; i < 12; i++) {
    const [x, y, z] = await pos(), yaw = Math.PI * 2 * i / 12;
    const px = x + 2.98 * Math.sin(yaw), pz = z + 2.98 * Math.cos(yaw);
    const floor = `world.ray(Vector3(${px},${y + 1},${pz}),Vector3(${px},${y - 1},${pz}),1)`;
    if (await ask(floor + '.is_empty()') !== 'false') continue;
    const py = Number(await ask(floor + '.position.y'));
    if (!Number.isFinite(py) || Math.abs(py - y) > .55) continue;
    const view = `world.ray(Vector3(${px},${py + 1.5},${pz}),Vector3(${x},${y + 1.2},${z}),1)`;
    if (await ask(view + '.is_empty()') !== 'true') continue;
    await ask(`player.place(Vector3(${px},${py + .02},${pz}),${yaw - .16})`);
    await ask('player.set("pitch",-0.12)');
    placed = true;
    break;
  }
  assert.ok(placed, 'no clear view of the gas carrier');
  log('approached the carrier at', await ask(actor + '.draw'), 'with', hp, 'hp');
  await page.until(async () => await ask(clouds + '.size()') === '1', 14000);
  assert.equal(Number(await ask(clouds + '[0].r')), 3.6);
  assert.ok(Number(await ask(clouds + '[0].left')) <= 5);
  await page.until(async () => Number(await ask(health)) < hp, 3200);
  log('cloud received, hp now', await ask(health));
  await Bun.sleep(510);
  await page.shot(join(out, 'fumes.png'));
  await page.until(async () => await ask(clouds + '.is_empty()') === 'true', 7000);
  delete page.onText;
  assert.ok(ticks.length && ticks[0] < 5, 'no five-point poison tick in the cloud');
  log('five-point ticks at', ticks.map(t => t.toFixed(2)), 's');
}

let page;
try {
  const selector = mode === 'unselected' ? '' : '&specialists=1';
  page = await open(origin + '/?debug&join=Lookout&server=' + socket + selector,
    { profile, size: [1440, 900], network: true });
  const ask = code => page.eval('k16(' + JSON.stringify(code) + ')');
  const group = 'module("zombies")', horde = group + '.horde';
  await page.until(() => page.log.some(([, t]) => t.includes('site: ready')), 240000);
  assert.equal(await ask('module("net").specialists'), String(enabled));
  assert.equal(await ask(horde + '.specialists'), String(enabled));
  await page.until(async () => Number(await ask('module("net").my_id')) > 0, 90000);
  log('joined local server');
  await page.click();
  await ask('module("audio").load_siege()');
  await ask(horde + '.load_models()');
  await page.until(async () => await ask(horde + '.ready_to_draw') === 'true', 240000);
  await page.until(async () => await ask('module("audio")._waiting') === '0', 90000);
  const loaded = page.net().filter(r => r.url.includes('/models/specialists/'));
  const sounds = await Bun.file(join(build, '../game/zombies/specialist_mix.json')).json();
  for (const title of Object.keys(sounds)) {
    assert.equal(await ask('module("audio").has("' + title + '")'), String(enabled), title);
  }
  assert.equal(page.net().some(r => r.url.includes('/sfx/specialists.bin')), enabled);
  assert.equal(loaded.length > 0, enabled);
  assert.ok(page.sockets().length && page.sockets().every(s => s === socket));
  assert.equal(Number(await ask(horde + '._rigs.size()')), enabled ? 18 : 7);
  if (enabled) {
    for (const id of Object.keys(sources)) {
      const rig = horde + '._rigs["' + id + '"]';
      assert.equal(Number(await ask(rig + '.looks["' + id + '"].size()')), 3, id);
      assert.equal(Number(await ask(rig + '.bones.size()')), 53, id);
      const action = { frog: 'Leap', jumper: 'Leap', pinhead: 'Charge', vomit: 'Spit',
        gas: 'Spit', incubus: 'Scream', witch: 'Scream', sprinter: 'Run2' }[id] ?? 'Bite';
      assert.equal(await ask(rig + '.has("' + action + '")'), 'true', id + ' ' + action);
      assert.ok(loaded.some(r => r.url.includes('zombies_' + id + '.glb') && r.status === 200), id);
    }
  }
  log('models ready, requests for the expansion', loaded.length);
  const ids = async () => JSON.parse(await ask(group + '.all.keys()'));
  const found = new Map(), active = new Set(await ids());
  await ask(group + '.siege(true)');
  await page.until(async () => {
    for (const key of await ids()) {
      if (active.has(key)) continue;
      const z = group + '.all[' + key + ']';
      const role = await ask(z + '.specialist');
      if (role) {
        assert.ok(enabled && Object.hasOwn(sources, role), role);
        if (await ask(z + '.body != null') !== 'true') continue;
        assert.equal(await ask(z + '.body.look.id'), role);
        assert.equal(await ask(z + '.body.look.source'), sources[role]);
        found.set(role, key);
        log('spawn', role, key);
      }
      active.add(key);
    }
    return enabled ? found.size === Object.keys(sources).length :
      (await ask(group + '.state.st')) === 'wave' && (await ids()).length >= 11;
  }, 125000);
  await page.shot(join(out, 'arrivals.png'));
  if (mode === 'encounter') {
    await encounter(ask, page, group + '.all[' + found.get('gas') + ']', group);
  } else {
    await Bun.sleep(14000);
  }
  await page.shot(join(out, 'approach.png'));
  if (enabled) {
    const boss = found.get('pinhead');
    assert.equal(await ask(group + '._seen_bosses[' + boss + ']'), 'z.special.pinhead');
  }
  await ask(group + '.siege(false)');
  assert.deepEqual([...found.keys()].sort(), enabled ? Object.keys(sources).sort() : []);
  assert.ok(page.sockets().every(s => s === socket));
  assert.deepEqual(page.faults, []);
  assert.deepEqual(page.log.filter(([k]) => k === 'exception'), []);
  log('PASS', found.size, 'specialists, no game errors or external sockets');
} finally {
  if (page) {
    await Bun.write(join(out, 'page.log'), page.log.map(([k, v]) => k + ' ' + v).join('\n'));
    await page.quit();
  }
  site.stop(true);
  if (app.exitCode === null) {
    app.kill('SIGTERM');
    await once(app, 'exit');
  }
}
