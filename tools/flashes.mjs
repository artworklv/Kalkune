#!/usr/bin/env bun
// Faults that stay for some frames only: a picture of the settled place does not show them.
//   flashes.mjs --profile <dir of agent_queue.py> [--shots <dir>]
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
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, shots: { type: 'string' } } });
const LOWER = 32 * 9 * 3;      // the lower half of the picture has the lawn
const sky = (hour, weather) => `module("environment").set_env({"hour":${hour},"rate":0.0,"weather":"${weather}"}, true, false)`;
const at = (x, z) => `[player.set("position", Vector3(${x}, module("territory").ground(${x},${z}), ${z})), player.reset_physics_interpolation()]`;      // not on the way to it
// name, the state before, the change, the part of the picture, the largest difference (mean of a colour channel)
const CHANGES = [
  ['the last light', [sky(16.75, 'clear'), at(24, -14)], sky(16.9, 'clear'), 0, 8],
  ['rain in the night', [sky(22, 'clear'), at(24, -14)], sky(22, 'rain'), 0, 8],
  ['a step over the lawn', [sky(12, 'cloudy'), at(0, 85)], at(13, 85), LOWER, 4],
  ['a step back', [], at(0, 85), LOWER, 4],
];
const server = serve(ROOT), page = await open(NEW.url(server.port), { profile: o.profile });
const run = (code) => page.eval(`k16(${JSON.stringify(code)})`), bad = [];
if (o.shots) mkdirSync(o.shots, { recursive: true });
try {
  await page.until(() => NEW.ready(page), 600000);
  for (const hide of ['module("hud")._layer.set_visible(false)', 'module("map")._hud.set_visible(false)', 'module("weapons").hands.set_visible(false)', 'player.set("flies", true)', 'player.set("yaw", 0.3)']) await run(hide);
  await Bun.sleep(8000);
  for (const [name, before, change, from, limit] of CHANGES) {
    for (const code of before) await run(code);
    await Bun.sleep(before.length ? 4000 : 0);
    const list = [];
    page.onFrame = (m) => { page.send('Page.screencastFrameAck', { sessionId: m.sessionId }); list.push(m.data); };
    await page.send('Page.startScreencast', { format: 'jpeg', quality: 80, maxWidth: 640, maxHeight: 360 });
    await Bun.sleep(300);
    const first = list.length;
    await run(change);
    await Bun.sleep(1500);
    await page.send('Page.stopScreencast');
    const settled = (await fields(page, list.at(-1))).slice(from), old = (await fields(page, list[first - 1])).slice(from);
    let worst = [0, 0], moved = false;
    for (const [i, data] of list.slice(first).entries()) {
      const now = (await fields(page, data)).slice(from);
      moved ||= apart(now, old) > 0.8;      // the frames before the change is in the picture do not count
      const d = moved ? apart(now, settled) : 0;
      if (d > worst[0]) worst = [d, i + first];
    }
    console.log(`${name}: ${list.length - first} frames, the worst is ${worst[0].toFixed(1)} from the settled picture (limit ${limit})`);
    if (o.shots) await Bun.write(join(o.shots, `${name.replaceAll(' ', '-')}.jpg`), Buffer.from(list[worst[1]], 'base64'));
    if (worst[0] > limit || list.length - first < 20) bad.push(name);
  }
} finally { page.close(); server.stop(true); }
if (bad.length) { console.log(`FAILED: ${bad.join(', ')}`); process.exit(1); }
