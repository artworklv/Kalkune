#!/usr/bin/env bun
// Faults that stay for some frames only: a picture of the settled place does not show them.
//   flashes.mjs --profile <dir of agent_queue.py> [--shots <dir>] [--binary <browser>] [--port <of the page>]
// The page gives each frame that it draws. After a small change (the last light of the day goes, rain comes in the night, a step over the lawn) no frame
// may look unlike the settled picture: a material that waits for its program, a lawn that is drawn from the map of the last frame.
import { mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { apart, fields } from './picture.mjs';
import { NEW } from './places.mjs';

const ROOT = join(dirname(dirname(fileURLToPath(import.meta.url))), 'build/web');
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, shots: { type: 'string' }, binary: { type: 'string' }, port: { type: 'string', default: '0' } } });
const LOWER = 32 * 9 * 3;      // the lower half of the picture has the lawn
const ALONE = 1.5;
const sky = (hour, weather) => `module("environment").set_env({"hour":${hour},"rate":0.0,"weather":"${weather}"}, true, false)`;
const at = (x, z) => `[player.set("position", Vector3(${x}, module("territory").ground(${x},${z}), ${z})), player.reset_physics_interpolation()]`;      // not on the way to it
const look = (yaw) => `player.set("yaw", ${yaw})`;
// name, the state before, the change, the part of the picture, the largest difference (mean of a colour channel)
const CHANGES = [
  ['the last light', [sky(16.75, 'clear'), at(24, -14)], sky(16.9, 'clear'), 0, 8],
  ['rain in the night', [sky(22, 'clear'), at(24, -14)], sky(22, 'rain'), 0, 8],
  // a lamp with a shadow near a thing begins and ends: the pass of the moon goes into that of the lamp (web/src/passes.js)
  ['into the light of an entrance', [look(3.0), sky(22, 'clear'), at(24, -9), at(24, -30)], at(24, -9), 0, 8],
  ['out of the light', [], at(24, -30), 0, 8],
  ['a lamp goes out', [at(24, -9)], 'module("lamps").break_lamp(module("lamps")._outs[1].i, Vector3(0, -1, 0), true)', 0, 8],
  ['the sun rises', [look(0.3), sky(6.6, 'clear')], sky(7.4, 'clear'), 0, 12],
  // what walls hide is not drawn (web/src/occlusion.js): it must be there in the first frame in which it is seen
  ['a quick turn', [sky(12, 'clear'), at(24, -9), look(3.14)], look(0.0), 0, 4],
  ['the entrance opens at once', [look(0.0), 'player.set("position", Vector3(8.2, -0.9, 2.2))'], 'site.turn(72, -1.48, true)', 0, 4],
  ['out of a flat into the yard', ['player.set("position", Vector3(0.7, 0.03, 5))'], at(24, -9), 0, 4],
  ['a step over the lawn', [sky(12, 'cloudy'), at(0, 85)], at(13, 85), LOWER, 4],
  ['a step back', [], at(0, 85), LOWER, 4],
];
const server = serve(ROOT, { port: +o.port }), page = await open(NEW.url(server.port), { profile: o.profile, ...(o.binary && { binary: o.binary }) });
const run = (code) => page.eval(`k16(${JSON.stringify(code)})`), bad = [];
if (o.shots) mkdirSync(o.shots, { recursive: true });
try {
  await page.until(() => NEW.ready(page), 600000);
  for (const hide of ['module("hud")._layer.set_visible(false)', 'module("map")._hud.set_visible(false)', 'module("weapons").hands.set_visible(false)', 'player.set("flies", true)', 'player.set("yaw", 0.3)']) await run(hide);
  await Bun.sleep(8000);
  for (const [name, before, change, from, limit] of CHANGES) {
    for (const code of before) { await run(code); await Bun.sleep(4000); }      // each place loads what it needs
    const list = [];
    page.onFrame = (m) => { page.send('Page.screencastFrameAck', { sessionId: m.sessionId }); list.push(m.data); };
    await page.send('Page.startScreencast', { format: 'jpeg', quality: 80, maxWidth: 640, maxHeight: 360 });
    await Bun.sleep(300);
    const first = list.length;
    await run(change);
    await Bun.sleep(1500);
    await page.send('Page.stopScreencast');
    const settled = (await fields(page, list.at(-1))).slice(from), old = (await fields(page, list[first - 1])).slice(from);
    let worst = [0, 0], moved = false, alone = [0, 0], two = [];
    for (const [i, data] of list.slice(first).entries()) {
      const now = (await fields(page, data)).slice(from);
      moved ||= apart(now, old) > 0.8;      // the frames before the change is in the picture do not count
      const d = moved ? apart(now, settled) : 0;
      if (d > worst[0]) worst = [d, i + first];
      // one frame unlike the two beside it, while those are alike
      if (two.length === 2) { const a = Math.min(apart(two[1], two[0]), apart(two[1], now)) - apart(two[0], now); if (a > alone[0]) alone = [a, i + first - 1]; }
      two = [...two.slice(-1), now];
    }
    console.log(`${name}: ${list.length - first} frames, the worst is ${worst[0].toFixed(1)} from the settled picture (limit ${limit}), one frame alone ${alone[0].toFixed(1)} (limit ${ALONE})`);
    if (o.shots) await Bun.write(join(o.shots, `${name.replaceAll(' ', '-')}.jpg`), Buffer.from(list[worst[1]], 'base64'));
    if (worst[0] > limit || alone[0] > ALONE || list.length - first < 20) bad.push(name);
  }
} finally { page.close(); server.stop(true); }
if (bad.length) { console.log(`FAILED: ${bad.join(', ')}`); process.exit(1); }
