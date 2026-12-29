// The event log of the server for an agent: lines `time | LEVEL | KIND | key=value | …` (README of kalkune-16-server, "Event log").

/** One line as `{at, level, kind, …values}`, or null. A value with spaces or `|` stands in quotes. */
export function parse(line) {
  const parts = line.match(/(?:"(?:[^"\\]|\\.)*"|[^|"])+/g)?.map((p) => p.trim());
  if (!parts || parts.length < 3 || !/^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d/.test(parts[0])) return null;
  const e = { at: parts[0], level: parts[1], kind: parts[2] };
  for (const p of parts.slice(3)) {
    const i = p.indexOf('=');
    if (i < 1) continue;
    const v = p.slice(i + 1);
    e[p.slice(0, i)] = v.startsWith('"') ? v.slice(1, -1).replace(/\\(.)/g, (_, c) => (c === 'n' ? '\n' : c)) : v;
  }
  return e;
}

/** All lines of a question, page by page, at most `most`; `cut` = there are more. */
export async function all(api, query, most = 3000) {
  const lines = [];
  let cursor;
  do {
    const r = await api.get('logs/read', { ...query, limit: 500, cursor });
    lines.push(...r.lines);
    cursor = r.next;
  } while (cursor && lines.length < most);
  return { lines: lines.slice(0, most), cut: !!cursor || lines.length > most };
}

/** The day in Riga, `back` days ago. */
export const day = (back = 0) => new Intl.DateTimeFormat('sv-SE', { timeZone: 'Europe/Riga' }).format(Date.now() - back * 86_400_000);
const number = (v) => { const n = parseFloat(v); return Number.isFinite(n) ? n : null; };
const first = (e, ...keys) => { for (const k of keys) if (e[k] !== undefined) return e[k]; return undefined; };

const DAY = ['START', 'STOP', 'JOIN', 'LEAVE', 'DEATH', 'SECTOR', 'ASSAULT', 'TICK', 'PANIC', 'CLIENT', 'TEST'];

/** A day in numbers. Each kind has its own question, so KILL and SHOTS do not come over the line. */
export async function summary(api, date, room) {
  const got = {}, cut = [];
  for (const kind of DAY) {
    const r = await all(api, { from: `${date} 00:00:00`, to: `${date} 23:59:59.999`, kind, room });
    got[kind] = r.lines.map(parse).filter((e) => e?.kind === kind);
    if (r.cut) cut.push(kind);
  }
  const players = new Map(), of = (e) => { const name = e.player ?? '?'; if (!players.has(name)) players.set(name, { player: name, visits: 0, minutes: 0, deaths: 0 }); return players.get(name); };
  for (const e of got.JOIN) of(e).visits++;
  const why = {};
  for (const e of got.LEAVE) {
    of(e).minutes += (number(e.seconds) ?? 0) / 60;
    why[e.why ?? '?'] = (why[e.why ?? '?'] ?? 0) + 1;
  }
  for (const e of got.DEATH) of(e).deaths++;
  const ticks = got.TICK.map((e) => ({ at: e.at.slice(11, 19), p95: number(e.p95), max: number(e.max), zombies: number(e.zombies), players: number(e.players) }));
  return {
    date, versions: [...new Set(got.START.map((e) => e.version).filter(Boolean))], starts: got.START.length,
    players: [...players.values()].map((p) => ({ ...p, minutes: Math.round(p.minutes) })).sort((a, b) => b.minutes - a.minutes).slice(0, 30), players_all: players.size,
    leaves: why, deaths: got.DEATH.length,
    sectors: got.SECTOR.slice(-20).map((e) => { const { level, kind, ...rest } = e; return { ...rest, at: e.at.slice(11, 19) }; }), assaults: got.ASSAULT.length,
    errors: { panic: got.PANIC.length, pages: got.CLIENT.filter((e) => ['ERROR', 'WARN'].includes(e.level) || ['error', 'warn'].includes(e.what)).length },
    slowest_ticks_ms: ticks.filter((t) => t.max !== null).sort((a, b) => b.max - a.max).slice(0, 5), most_players: Math.max(0, ...ticks.map((t) => t.players ?? 0)), test_rooms: got.TEST.length,
    ...(cut.length && { cut: `only the first 3000 lines of ${cut.join(', ')}` }),
  };
}

/** Errors with the same words and other numbers are one group; the newest version comes first. */
export function group(lines) {
  const groups = new Map();
  let server = '?';
  const pages = new Map();
  for (const e of lines.map(parse).sort((a, b) => ((a?.at ?? '') < (b?.at ?? '') ? -1 : 1))) {
    if (!e) continue;
    if (e.kind === 'START') { server = e.version ?? server; continue; }
    const page = e.kind === 'CLIENT';
    if (page && e.what === 'load') { pages.set(e.player, /\b(?:version|build)[= ]"?([\w.-]+)/.exec(e.text)?.[1]); continue; }
    const text = first(e, 'text', 'why', 'error') ?? Object.entries(e).filter(([k]) => !['at', 'level', 'kind', 'player'].includes(k)).map(([k, v]) => `${k}=${v}`).join(' ');
    const from = page ? 'page' : 'server', version = e.version ?? (page ? pages.get(e.player) ?? '?' : server), key = `${from}|${version}|${e.kind}|${text.replace(/\d+(\.\d+)?/g, '#')}`;
    const g = groups.get(key) ?? { from, version, kind: e.kind, level: e.level, text: text.slice(0, 300), n: 0, players: new Set(), first: e.at, last: e.at };
    g.n += number(e.n) ?? 1;
    g.last = e.at;
    if (e.player) g.players.add(e.player);
    groups.set(key, g);
  }
  const newest = {};
  for (const g of groups.values()) { const k = `${g.from}|${g.version}`; if (!newest[k] || g.last > newest[k]) newest[k] = g.last; }
  return [...groups.values()].map((g) => ({ ...g, players: [...g.players].slice(0, 5), players_n: g.players.size }))
    .sort((a, b) => newest[`${b.from}|${b.version}`].localeCompare(newest[`${a.from}|${a.version}`]) || b.n - a.n);
}
