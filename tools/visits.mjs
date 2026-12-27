#!/usr/bin/env bun
// How long a player waits: first visits with an empty profile and return visits with the same one, of this game and the old one in turn.
//   visits.mjs --profile <dir of agent_queue.py> [--old <web/dist of the old game>] [--rounds 3] [--shots <dir>] [--root <web build>] [--log]
// A visit counts only when the world is in the picture at the moment "ready" and again at the yard (picture.mjs); else the tool fails.
// The driver keeps no files of its own, or the first visit would be no first one.
import { mkdirSync, rmSync } from 'node:fs';
import { loadavg } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { apart, check, fields } from './picture.mjs';
import { NEW, OLD, PLACES } from './places.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { profile: { type: 'string' }, old: { type: 'string' }, rounds: { type: 'string', default: '3' }, shots: { type: 'string' }, log: { type: 'boolean' }, root: { type: 'string', default: join(ROOT, 'build/web') } } });
const games = [['new', NEW, o.root], ...(o.old ? [['old', OLD, o.old]] : [])], times = {};
if (o.shots) mkdirSync(o.shots, { recursive: true });
let bad = 0;
for (let round = 1; round <= +o.rounds; round++) {
  for (const [name, game, root] of games) {
    const profile = join(o.profile, `visit-${name}`), server = serve(root, { headers: { 'cache-control': 'max-age=3600' } });
    rmSync(profile, { recursive: true, force: true });
    for (const visit of ['first', 'return']) {
      const page = await open('about:blank', { profile, env: { __GL_SHADER_DISK_CACHE: '0' } }), began = Date.now(), shot = async (n) => { if (o.shots) await page.shot(join(o.shots, `${name}-${visit}-${round}-${n}.png`)); };
      const load0 = loadavg()[0].toFixed(1);
      try {
        await page.send('Page.navigate', { url: game.url(server.port) });
        await page.until(() => (game.open ?? game.ready)(page), 600000);
        const time = (Date.now() - began) / 1000, at = await fields(page);
        await shot('ready');
        await Bun.sleep(3000);
        const d = apart(at, await fields(page));
        if (d > 12) throw new Error(`${name} ${visit}: NO NUMBER, 3 s after "ready" the picture is another one (${d.toFixed(1)} apart)`);
        await game.go(page, PLACES['yard noon']);
        for (let tries = 5; ; tries--) {
          await Bun.sleep(3500);
          try { await check(page, name, 'yard noon', { load: await game.load?.(page) }); break; } catch (e) { if (!tries) throw e; }
        }
        await shot('yard');
        ((times[name] ??= {})[visit] ??= []).push(time);
        console.log(name, visit, round, time.toFixed(1), 's, load', load0, page.log.find(([, t]) => t?.startsWith?.('programs:'))?.[1] ?? '', o.log ? page.log.filter(([, t]) => /: \d+ ms|ready in/.test(t)).map(([, t]) => t.slice(0, 60)).join(' | ') : '');
      } catch (e) { bad++; console.log(e.message); } finally { await page.quit(); }
    }
    server.stop(true);
    rmSync(profile, { recursive: true, force: true });
  }
}
for (const [name, t] of Object.entries(times)) for (const [visit, list] of Object.entries(t)) console.log(name.padEnd(4), visit.padEnd(7), list.map((s) => s.toFixed(1)).join('  '), ' median', list.toSorted((a, b) => a - b)[list.length >> 1].toFixed(1), 's');
if (bad) { console.log(`FAILED: ${bad} visits without their world`); process.exit(1); }
