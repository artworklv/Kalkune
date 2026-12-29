#!/usr/bin/env bun
// The pictures of the guns for the HUD, the shop and Controls: the game draws them from its own models (game/weapons/gun_icons.gd), each gun with the modules
// that it has when somebody gets it. They go to the sheets of the icons; then run tools/icons.py.
//   guns.mjs --profile <dir of agent_queue.py> --out <directory of the sheets> [--root build/web]
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') } } });
const guns = (await Bun.file(join(ROOT, 'game/weapons/arsenal.json')).json()).guns, ICONS = { c4: 1, flamer: 1, katana: 1 };      // these have an icon
const web = serve(o.root), page = await open(`http://127.0.0.1:${web.port}/?debug&server=ws://127.0.0.1:9/ws`, { profile: o.profile, size: [960, 540], expected: /tile|server|link|no icon gun/i });
try {
  const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`), of = (w) => `module("weapons").icons.of(${w}, module("weapons").icons.plain(${w}))`;
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  for (const [w, g] of guns.entries()) {
    if (ICONS[g.id]) continue;
    await ask(of(w));
    let png = '';
    await page.until(async () => (png = await ask(`module("weapons").icons.png(${w})`)).length > 400, 60000);
    await Bun.write(join(o.out, `gun_${w}.png`), Buffer.from(png, 'base64'));
    console.log(w, g.id);
  }
} finally { page.close(); web.stop(true); }
process.exit(0);
