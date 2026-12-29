// The event log of the server for an agent: lines `time | LEVEL | KIND | key=value | …` (README of kalkune-16-server, "Event log").

import { Problem } from './api.mjs';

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

/** The day in Riga, `back` days ago. */
export const day = (back = 0) => new Intl.DateTimeFormat('sv-SE', { timeZone: 'Europe/Riga' }).format(Date.now() - back * 86_400_000);

/** `2026-12-29 20:41`, `2026-12-29` or `20:41` (today) as [day, clock]. */
function moment(text, clock) {
  const [, date, time] = /^(\d{4}-\d\d-\d\d)?[ T]?(\d\d?:\d\d(?::\d\d(?:\.\d+)?)?)?$/.exec(text.trim()) ?? [];
  if (!date && !time) throw new Problem(`"${text}" is no time: write "2026-12-29 20:41", "2026-12-29" or "20:41" for today (Riga).`);
  return [date ?? day(), time ? (time[1] === ':' ? `0${time}` : time) : clock];
}

/** The files of the log from day `a` to day `b`, the oldest first. A file has its day in its name; a day can have more than one. */
async function filesOf(api, a, b) {
  const { files } = await api.get('logs');
  return files.map((f) => f.name).filter((n) => { const d = /\d{4}-\d\d-\d\d/.exec(n)?.[0]; return d >= a && d <= b; }).sort();
}

/**
 * The lines from `from` to `to`, file by file (the server reads one file for a question and takes only a clock time). `next` = "<file>|<cursor of the server>".
 * A search that finds nothing for a long time ends after `CALLS` questions with a `next`.
 */
const CALLS = 40;
export async function read(api, { from, to, file, ...filter }, limit, cursor) {
  const [a, since] = moment(from ?? to?.match(/^\d{4}-\d\d-\d\d/)?.[0] ?? day(), ''), [b, until] = moment(to ?? day(), '');
  const files = file ? [file] : await filesOf(api, a, b);
  if (!files.length) throw new Problem(`The log has no file from ${a} to ${b}. logs_list has the days.`);
  let [at, mark] = cursor ? cursor.split('|') : [files[0], ''], k = files.indexOf(at);
  if (k < 0) throw new Problem('This cursor belongs to another question: call again without it.');
  const lines = [];
  for (let calls = 0; calls < CALLS; calls++) {
    const of = /\d{4}-\d\d-\d\d/.exec(files[k])?.[0];
    const r = await api.get('logs/read', { ...filter, file: files[k], from: file || of === a ? since : '', to: file || of === b ? until : '', limit: limit - lines.length, cursor: mark });
    lines.push(...r.lines);
    mark = r.next ?? '';
    if (!mark) k++;
    if (k >= files.length) return { lines, files };
    if (lines.length >= limit) break;
  }
  return { lines, files, next: `${files[k]}|${mark}` };
}

/** All lines of a question, at most `most`; `cut` = there are more. */
export async function all(api, query, most = 10_000) {
  const lines = [];
  let cursor;
  do {
    const r = await read(api, query, Math.min(1000, most - lines.length), cursor);
    lines.push(...r.lines);
    cursor = r.next;
  } while (cursor && lines.length < most);
  return { lines, cut: !!cursor };
}

const number = (v) => { const n = parseFloat(v); return Number.isFinite(n) ? n : null; };
const first = (e, ...keys) => { for (const k of keys) if (e[k] !== undefined) return e[k]; return undefined; };

const DAY = ['START', 'STOP', 'JOIN', 'LEAVE', 'DEATH', 'SECTOR', 'ASSAULT', 'TICK', 'PANIC', 'CLIENT', 'TEST'];

/** A day in numbers. The question names its kinds, so KILL and SHOTS do not come over the line. */
export async function summary(api, date) {
  const { lines, cut } = await all(api, { from: date, to: date, kind: DAY.join() }), got = Object.fromEntries(DAY.map((k) => [k, []]));
  for (const e of lines.map(parse)) if (e) got[e.kind]?.push(e);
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
    ...(cut && { cut: 'only the first 10,000 lines of the day' }),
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
