#!/usr/bin/env bun
// Writes build/web/programs.bin: the texts of the shaders that the first picture needs (web/src/shaderStore.js). It opens the page in a
// Chromium with ?collect: the page notes the programs and compiles none, so a computer without a graphics card can do it.
//   programs.mjs [--profile <dir of agent_queue.py>]
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { slowMath } from './fastMath.mjs';
import { open, serve } from './page.mjs';

const ROOT = join(dirname(dirname(fileURLToPath(import.meta.url))), 'build/web');
const { values: o } = parseArgs({ options: { profile: { type: 'string' } } });
const binary = [process.env.CHROME, '/usr/sbin/chromium', '/usr/bin/google-chrome', '/usr/bin/chromium'].find((f) => f && existsSync(f));
if (!binary) throw new Error('no Chromium: set CHROME');
const own = o.profile ? null : mkdtempSync(join(tmpdir(), 'k16-programs-'));
// the texts that reach the driver now: those of the engine for its canvas, its sky and its copies
const before = `window.sources = new Set(); { const P = WebGL2RenderingContext.prototype, f = P.shaderSource; P.shaderSource = function (s, text) { sources.add(text); f.call(this, s, text); }; }`;
const server = serve(ROOT), page = await open(`http://127.0.0.1:${server.port}/?debug&collect&server=ws://127.0.0.1:9`, { profile: o.profile ?? own, binary, before, flags: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--no-sandbox'] });
try {
  await page.until(() => page.log.some(([, text]) => /site: ready/.test(text)), 600000);
  const n = await page.eval('kalkune.programs.counts.asked');
  const file = Buffer.from(await page.eval('kalkune.collected()'), 'base64');
  const bad = [...new Set(page.faults)];      // a world with a hole has not all programs
  if (bad.length) throw new Error(`the page has ${bad.length} faults: ${bad.slice(0, 5).map((t) => t.slice(0, 200)).join('; ')}`);
  if (n < 150) throw new Error(`only ${n} programs, about 200 are normal: the page ended before the whole world was in its picture`);
  const [texts, slow] = await page.eval(`((slow) => { const all = [...new Set([...sources, ...kalkune.programs.used.flat()])]; return [all.length, all.filter(slow).map((t) => t.split('\\n').find(slow))]; })(${slowMath})`);
  if (slow.length) throw new Error(`${slow.length} shaders call isnan() or isinf() (tools/fastMath.mjs says why not): ${slow[0]}`);
  await Bun.write(join(ROOT, 'programs.bin'), file);
  console.log(`programs.bin: ${n} programs, ${texts} texts without slow mathematics, ${(file.length / 1024).toFixed(0)} KB`);
} finally {
  page.close();
  server.stop(true);
  if (own) rmSync(own, { recursive: true, force: true });
}
