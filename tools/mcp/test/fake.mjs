#!/usr/bin/env bun
// A small stand-in of kalkune-16-server: the shapes of its admin API and a game of one player and one zombie. As a program it takes the variables of
// the real binary (K16_ADDR, K16_ADMIN_TOKEN_SHA256).
import { createHash } from 'node:crypto';
import { WORLD } from '../world.mjs';

export const LOG = [
  '2026-12-28 23:00:00.000 | INFO | DEATH     | player=Edgar#2 | by="zombie fat"',
  '2026-12-29 18:00:00.000 | INFO | START    | version=aaa111',
  '2026-12-29 18:01:00.000 | INFO | JOIN     | player=Edgar#12 | sector=home',
  '2026-12-29 18:01:30.000 | INFO | CLIENT    | player=Edgar#12 | what=load | n=1 | text="play=9.1 s version=p1 Chrome 143"',
  '2026-12-29 18:02:00.000 | WARN | CLIENT   | player=Edgar#12 | what=warn | n=2 | text="slow frame 31 ms"',
  '2026-12-29 18:03:00.000 | INFO | TICK     | p50=2.1 | p95=5.0 | max=44.5 | zombies=60 | players=2',
  '2026-12-29 18:04:00.000 | INFO | DEATH    | player=Edgar#12 | by=fat#882',
  '2026-12-29 18:05:00.000 | INFO | LEAVE    | player=Edgar#12 | why=silent | seconds=240',
  '2026-12-29 19:00:00.000 | INFO | START    | version=bbb222',
  '2026-12-29 19:00:30.000 | INFO | CLIENT    | player=Anna#3 | what=load | n=1 | text="play=8.0 s version=p2 Chrome 143"',
  '2026-12-29 19:00:31.000 | INFO | CLIENT    | player=Juris#4 | what=load | n=1 | text="play=8.0 s version=p2 Firefox 140"',
  '2026-12-29 19:01:00.000 | ERROR | CLIENT   | player=Anna#3 | what=error | n=1 | text="no \\"door\\" | 17"',
  '2026-12-29 19:02:00.000 | ERROR | CLIENT   | player=Juris#4 | what=error | n=1 | text="no \\"door\\" | 18"',
  '2026-12-29 19:03:00.000 | ERROR | SAVE     | text="disk is full"',
];
const zombies = Array.from({ length: 70 }, (_, i) => ({ id: i + 1, kind: i % 9 ? 'walker' : 'fat', p: [i, 0, 0], hp: 100 }));

/** `rooms: false` = an old server: it does not know the field `room` of `join`. */
export function fake({ hash, port = 0, rooms = true, frame = 200 }) {
  const calls = [], open = new Map();
  let last = 0;
  const no = (status, error) => Response.json({ error }, { status });
  const READ = {
    status: () => ({ version: 'bbb222', tick: { p95: 5 }, players: 1 }), players: () => ({ players: [{ name: 'Edgar#12', hp: 90 }] }), zombies: (q) => ({ zombies: zombies.filter((z) => !q.kind || z.kind === q.kind) }),
    vehicles: () => ({ vehicles: [{ id: 0, seats: [0, 0] }] }), sectors: () => ({ sectors: [{ id: 'home', state: 'free' }] }), 'sector/manor': () => ({ id: 'manor', state: 'held' }), war: () => ({ n: 3 }), commander: () => ({ who: 'dispatcher' }),
    events: () => ({ events: [] }), turrets: () => ({ turrets: [] }), works: () => ({ works: [] }), folk: () => ({ folk: [] }), ai: () => ({ month_usd: 1 }), logs: () => ({ files: [{ name: 'events-2026-12-28_2359.zip', bytes: 90 }, { name: 'events-2026-12-29.txt', bytes: 900 }] }),
    state: (q) => (q.path === 'war' ? { v: 1, saved: 1 } : null),
    'logs/read': (q) => {
      // as the real one: `from` and `to` are times of the clock in one file
      const all = LOG.filter((l) => q.file.includes(l.slice(0, 10)) && (!q.kind || q.kind.split(',').includes(l.split('|')[2].trim())) && (!q.q || l.includes(q.q)) && (!q.player || l.includes(q.player)) && (!q.from || l.slice(11, 23) >= q.from) && (!q.to || l.slice(11, 11 + q.to.length) <= q.to));
      const from = Number(q.cursor ?? 0), to = from + Math.min(Number(q.limit), 3);      // short pages, so a client must follow `next`
      return { lines: all.slice(from, to), ...(to < all.length && { next: String(to) }) };
    },
  };
  const server = Bun.serve({
    port, hostname: '127.0.0.1',
    async fetch(req, server) {
      const url = new URL(req.url), path = url.pathname.slice(1);
      if (path === 'healthz') return new Response('ok players=1 spectators=0');
      if (path === 'ws') return server.upgrade(req, { data: {} }) ? undefined : new Response('', { status: 400 });
      if (!path.startsWith('admin/')) return new Response('', { status: 404 });
      const token = req.headers.get('authorization')?.replace('Bearer ', '') ?? '';
      if (createHash('sha256').update(token).digest('hex') !== hash) return no(401, `wrong token ${token}`);
      const what = path.slice(6), q = Object.fromEntries(url.searchParams), body = req.method === 'POST' ? await req.json() : undefined;
      calls.push({ method: req.method, what, q, body });
      if (req.method === 'GET') {
        if (what === 'test/rooms') return Response.json({ rooms: [...open.values()] });
        if (what === 'logs/tail') return new Response(new ReadableStream({ async start(c) { for (const l of LOG.slice(0, 3)) c.enqueue(`data: ${l}\n\n`); } }), { headers: { 'content-type': 'text/event-stream' } });
        if (what === 'logs/read' && calls.filter((c) => c.what === what).length === 2) return no(429, 'the search is busy');
        const r = READ[what]?.(q);
        return r ? Response.json(r) : no(404, 'unknown path');
      }
      if (what === 'test/rooms') { const id = `r${++last}x`; open.set(id, { room: id, join: id }); return Response.json(open.get(id)); }
      const [, id, act] = /^test\/rooms\/([^/]+)(\/do)?$/.exec(what) ?? [];
      if (!open.has(id)) return no(404, 'no such room');
      if (req.method === 'DELETE') { open.delete(id); return Response.json({ closed: id }); }
      return act && body.do !== 'nonsense' ? Response.json({ ok: true, body }) : no(400, 'unknown action');
    },
    websocket: {
      message(ws, m) {
        if (typeof m !== 'string') { if (m[0] === 1) ws.data.p = [1, 5, 9].map((o) => m.readInt32LE(o) / 100); ws.data.frames = (ws.data.frames ?? 0) + 1; return; }
        const e = JSON.parse(m), say = (o) => ws.send(JSON.stringify(o));
        calls.push({ ws: e.t, e });
        if (e.t === 'join') {
          if (e.v !== WORLD.proto) { say({ t: 'stale', v: WORLD.proto }); return ws.close(); }
          if (rooms && e.room && !open.has(e.room)) { say({ t: 'noroom' }); return ws.close(); }
          ws.data.hp = 100;
          say({ t: 'welcome', id: 7, ...(rooms && e.room && { room: e.room }), spec: e.spec, players: [], env: { hour: 14.5, rate: 0, weather: 0 }, weapons: [0.5, 0.1, 0.1].map((reload) => ({ dmg: 50, cd: 0.05, mag: 30, reload, range: 150 })), cars: [{ c: 0, kind: 1, p: [5, 0, 0], q: [0, 0, 0, 1], home: [5, 0, 0, 0], seats: Array(8).fill(0), auth: 0, hp: 1500, st: 0, arms: [50, 250] }], zombies: [{ id: 5, k: 0, p: [20, 0, 0], yaw: 0, hp: 100, max: 100, lost: 0, how: 0, own: 7 }], folk: [], war: { rows: [['home', 'free', 0, 50]] } });
          if (!e.spec) { say({ t: 'spawn', id: 7, p: [0, 0, 0], yaw: 0 }); say({ t: 'inv', hp: 100, armor: 0, ammo: [0, 30, 10] }); }
          return undefined;
        }
        if (e.t === 'ping') say({ t: 'pong', c: e.c });
        if (e.t === 'land' && e.z) { ws.data.hp -= 50; say(ws.data.hp > 0 ? { t: 'zhurt', z: 5, hp: ws.data.hp, by: 7, lost: 0 } : { t: 'zdie', z: 5, by: 7, w: 1, p: [0, 0, 0] }); }
        if (e.t === 'sit') { say({ t: 'seat', c: e.c, s: e.s, id: 7 }); say({ t: 'cauth', c: e.c, id: 7 }); }
        if (e.t === 'unsit') say({ t: 'seat', c: 0, s: 0, id: 0 });
        return undefined;
      },
    },
  });
  return { server, calls, open, url: `http://127.0.0.1:${server.port}` };
}

if (import.meta.main) fake({ hash: process.env.K16_ADMIN_TOKEN_SHA256, port: Number(process.env.K16_ADDR.split(':')[1]) });
