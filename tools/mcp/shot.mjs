// One picture of a test room in a browser without a window and without sound. It takes its turn in the queue of the agents, where there is one.
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { open, serve } from '../page.mjs';
import { PAGE, Problem } from './api.mjs';
import { published } from './project.mjs';
import { queue, run } from './rooms.mjs';

/** The published page from this computer: Chrome lets no page of the internet speak to a server here. */
function mirror(port) {
  const kept = new Map();
  return Bun.serve({ port, hostname: '127.0.0.1', idleTimeout: 120, async fetch(req) {
    const path = new URL(req.url).pathname.slice(1);
    if (!kept.has(path)) kept.set(path, fetch(new URL(path, PAGE)).then(async (r) => ({ status: r.status, type: r.headers.get('content-type'), body: await r.arrayBuffer() })));
    const r = await kept.get(path);
    return new Response(r.body, { status: r.status, headers: r.type ? { 'content-type': r.type } : {} });
  } });
}

async function browser(work) {
  const q = queue(), own = mkdtempSync(join(tmpdir(), 'k16-shot-')), me = ['--as', `mcp-${process.pid}`];
  let profile = own;
  try {
    if (q) {
      const r = await run(['python3', q, 'acquire', 'chrome', '--why', 'one picture for an agent (page_shot)', '--wait', '40', ...me], { ms: 60_000 });
      if (r.code) throw new Problem(r.code === 75 ? 'All browsers of this computer are in use, and the place in the queue is kept. Call page_shot again in a minute.' : `The queue gives no browser: ${(r.err || r.out).trim().slice(0, 300)}`);
      profile = /--user-data-dir=(\S+)/.exec(r.out)?.[1] ?? own;
    }
    return await work(profile);
  } finally {
    if (q) await run(['python3', q, 'release', ...me]);
    rmSync(own, { recursive: true, force: true });
  }
}

/** `{image, facts}`: the picture as JPEG in base64. */
export async function shot(room, { at, yaw = 0, pitch = 0, size = [1280, 720], settle = 4, build }) {
  if (build && !existsSync(join(build, 'index.html'))) throw new Problem(`There is no build in ${build}: tools/build.sh makes build/web.`);
  if (room.where === 'live' && build) throw new Problem('A build of this computer never speaks to the live host. Use a local room for it.');
  // a page that does not know rooms would stand in the live game
  if (!build && !/"room"/.test((await published('game/net/net.gd')).text)) throw new Problem('The published page does not know test rooms yet (?room=). Give build=<directory of a new build> with a local room.');
  return browser(async (profile) => {
    const site = room.where === 'live' ? null : build ? serve(build, { port: room.server.pagePort }) : mirror(room.server.pagePort);
    const url = new URL(site ? `http://127.0.0.1:${room.server.pagePort}/` : PAGE), ask = url.searchParams;
    ask.set('join', 'mcp-eye');
    ask.set('room', room.join);
    if (site) { ask.set('debug', ''); ask.set('server', room.api.ws); }
    let page;
    const code = process.exitCode;
    try {
      page = await open(url.href, { profile, size, binary: process.env.CHROME || '/usr/sbin/chromium' });
      const k16 = (text) => page.eval(`k16(${JSON.stringify(text)})`);
      if (site) {
        await page.until(async () => await page.eval('!!window.k16') && Number(await k16('module("net").my_id').catch(() => 0)) > 0, 240_000);
        const [x, y, z] = at;
        await k16(`player.place(Vector3(${x}, ${y + 1}, ${z}), ${yaw})`);
        await page.until(async () => (await k16(`module("territory").ready_at(${x}, ${z})`)) === 'true', 60_000).catch(() => {});
        const ground = Number(await k16(`module("territory").ground(${x}, ${z})`));
        await k16(`player.place(Vector3(${x}, ${(Number.isFinite(ground) ? ground : y) + 0.05}, ${z}), ${yaw})`);
        await k16(`player.set("pitch", ${pitch})`);
      } else {
        await page.until(() => page.log.some(([, text]) => /site: ready/.test(text)), 240_000);
      }
      await Bun.sleep(settle * 1000);
      const { data } = await page.send('Page.captureScreenshot', { format: 'jpeg', quality: 72 });
      return { image: data, facts: { room: room.key, at: site ? at : 'the place where the server put the player', faults: page.faults.slice(0, 5).map((f) => f.slice(0, 300)) } };
    } finally {
      page?.close();
      site?.stop(true);
      process.exitCode = code;      // page.mjs makes a run red for a fault of the page; here it is a fact of the answer
    }
  });
}
