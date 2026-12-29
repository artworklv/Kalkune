// What an agent can read without the admin API: the documents and data of both repositories, the last releases, the published page.
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { basename, join } from 'node:path';
import { PAGE, Problem } from './api.mjs';
import { run, serverFiles, serverRepo } from './rooms.mjs';
import { ROOT, WORLD } from './world.mjs';

const REPOS = { page: 'edgarMeinart/Kalkune', server: 'edgarMeinart/kalkune-16-server' };
const server = () => { try { return serverFiles(); } catch { return null; } };

// ---- documents

/** The documents by name: `modules.md`, `changelog/…`, and those of the server with `server/` before them. */
export function docs() {
  const files = new Map(), add = (prefix, dir, sub = '') => {
    const at = join(dir, sub);
    if (existsSync(at)) for (const f of readdirSync(at).sort()) if (f.endsWith('.md')) files.set(`${prefix}${f}`, join(at, f));
  };
  add('', ROOT);
  add('', ROOT, 'docs');
  add('changelog/', ROOT, 'changelog');
  const other = server();
  if (other) add('server/', other);
  return files;
}
export function doc(name) {
  const file = docs().get(name);
  if (!file) throw new Problem(`There is no document "${name}". Some names: ${[...docs().keys()].filter((k) => !k.startsWith('changelog/')).join(', ')}.`);
  return readFileSync(file, 'utf8');
}

/** The sections that have the most words of `query`: file, line, heading and the lines round the best place. */
export function search(query, { file = '', limit = 8, offset = 0 } = {}) {
  const words = [...new Set(query.toLowerCase().split(/\s+/).filter(Boolean))], found = [];
  for (const [name, path] of docs()) {
    if (file && !name.includes(file)) continue;
    const lines = readFileSync(path, 'utf8').split('\n');
    for (let from = 0; from < lines.length;) {
      let to = from + 1;
      while (to < lines.length && !/^#{1,4} /.test(lines[to])) to++;
      const text = lines.slice(from, to).map((l) => l.toLowerCase());
      const has = words.filter((w) => text.some((l) => l.includes(w))).length;
      if (has && has >= words.length / 2) {
        const value = text.map((l) => words.filter((w) => l.includes(w)).length), best = value.indexOf(Math.max(...value)), head = words.filter((w) => text[0].includes(w)).length;
        const at = Math.max(0, best - 1);
        found.push({ has, score: head * 5 + value[best] * 2 + Math.min(value.filter(Boolean).length, 10) / 10 - (name.startsWith('changelog/') ? 3 : 0), file: name, line: from + at + 1, heading: lines[from].replace(/^#+ /, '').slice(0, 100), text: lines.slice(from + at, Math.min(to, from + at + 5)).join('\n').slice(0, 700) });
      }
      from = to;
    }
  }
  // the sections with the most words; those with all of them when there is one
  const most = Math.max(0, ...found.map((f) => f.has)), best = found.filter((f) => f.has === most).sort((a, b) => b.score - a.score);
  return { found: best.length, ...(best.length && most < words.length && { note: `no section has all words; these have ${most} of ${words.length}` }), results: best.slice(offset, offset + limit).map(({ score, has, ...r }) => r), ...(offset + limit < best.length && { next: String(offset + limit) }) };
}

// ---- data

export function dataFiles() {
  const files = new Map(), other = server();
  if (other) for (const f of readdirSync(join(other, 'data'))) if (f.endsWith('.json')) files.set(basename(f, '.json'), join(other, 'data', f));
  // the files of this repository win: they are where a person changes them
  for (const f of ['data/sectors.json', 'data/war.json', 'data/commanders.json', 'game/weapons/arsenal.json']) files.set(basename(f, '.json'), join(ROOT, f));
  return files;
}

/** A part of a data file by a path as `sectors.manor.breach.0.p`: a list takes a number or the `id` of an element. */
export function data(name, path = '', most = 8000) {
  const file = dataFiles().get(name);
  if (!file) throw new Problem(`There is no data file "${name}". The names are: ${[...dataFiles().keys()].sort().join(', ')}.`);
  let at = JSON.parse(readFileSync(file, 'utf8')), way = name;
  for (const step of path.split('.').filter(Boolean)) {
    const next = Array.isArray(at) ? at[/^\d+$/.test(step) ? Number(step) : at.findIndex((x) => x?.id === step)] : at && Object.hasOwn(at, step) ? at[step] : undefined;
    if (next === undefined) throw new Problem(`"${way}" has no "${step}". It has: ${outline(at)}.`);
    at = next;
    way += `.${step}`;
  }
  const text = JSON.stringify(at);
  if (text.length <= most) return { path: way, value: at };
  return { path: way, too_long: `${text.length} characters; ask for a part`, has: outline(at) };
}
function outline(v) {
  if (Array.isArray(v)) return `a list of ${v.length}${v[0]?.id ? ` with the ids ${v.slice(0, 60).map((x) => x.id).join(', ')}` : ', by number from 0'}`;
  return v && typeof v === 'object' ? `the keys ${Object.keys(v).slice(0, 80).join(', ')}` : JSON.stringify(v)?.slice(0, 100);
}

// ---- releases and the page

const row = (r) => ({ commit: r.head_sha.slice(0, 12), title: r.display_title.slice(0, 120), state: r.conclusion || r.status, at: r.created_at, minutes: Math.round((Date.parse(r.updated_at) - Date.parse(r.created_at)) / 6000) / 10, url: r.html_url });

/** The releases of a repository: from the public API, or with the login of gh, or null when neither can see it. */
async function runs(repo, limit) {
  const path = `repos/${repo}/actions/runs?branch=main&event=push&per_page=${limit}`;
  const open = await fetch(`https://api.github.com/${path}`, { headers: { Accept: 'application/vnd.github+json' }, signal: AbortSignal.timeout(15_000) }).then((r) => (r.ok ? r.json() : null), () => null);
  const got = open ?? await run(['gh', 'api', path], { ms: 30_000 }).then((r) => (r.code ? null : JSON.parse(r.out)), () => null);
  return got && got.workflow_runs.map(row);
}

export async function deploys(limit = 5) {
  const [page, closed] = await Promise.all([runs(REPOS.page, limit), runs(REPOS.server, limit)]), out = { page: page ?? [], server: closed ?? [] };
  if (!page) out.page_unknown = 'GitHub gives no answer: 60 questions in an hour are free without a login of gh.';
  if (!closed) {
    // the repository of the server is private: its merges are known from git, the state of a release is not
    const repo = serverRepo();
    await run(['git', '-C', repo, 'fetch', '--quiet', 'origin', 'main'], { ms: 20_000 });
    const { out: log } = await run(['git', '-C', repo, 'log', '--first-parent', `-${limit}`, '--format=%H%x09%cI%x09%s', 'origin/main']);
    out.server = log.trim().split('\n').filter(Boolean).map((l) => l.split('\t')).map(([commit, at, title]) => ({ commit: commit.slice(0, 12), title: title.slice(0, 120), state: 'unknown', at }));
    out.server_note = 'gh has no login, so these are the merges on main and not the releases. status has the version that runs.';
  }
  return out;
}

/** A file of the release of the page that is online now. */
export async function published(path) {
  const { page } = await deploys(10), now = page.find((d) => d.state === 'success');
  if (!now) throw new Problem('None of the last ten releases of the page is known to be good: look at deploys.');
  const r = await fetch(`https://raw.githubusercontent.com/${REPOS.page}/${now.commit}/${path}`, { signal: AbortSignal.timeout(15_000) });
  if (!r.ok) throw new Problem(`GitHub has no ${path} of ${now.commit} (${r.status}).`);
  return { ...now, text: await r.text() };
}

/** The protocol of a server without a visit: a `join` with the number 0 gets `stale` with the number of the server. */
export const protocol = (ws, origin) => new Promise((done) => {
  const link = new WebSocket(ws, { headers: { Origin: origin } }), end = (v) => { clearTimeout(timer); link.close(); done(v); }, timer = setTimeout(() => end(null), 8000);
  link.onopen = () => link.send(JSON.stringify({ t: 'join', name: 'mcp-check', spec: true, v: 0, n: [] }));
  link.onmessage = ({ data: text }) => { try { const e = JSON.parse(text); end(e.t === 'stale' ? e.v : null); } catch { end(null); } };
  link.onerror = () => end(null);
});

export async function pageCheck(api) {
  const t = performance.now(), page = await fetch(PAGE, { signal: AbortSignal.timeout(15_000) }).then(async (r) => ({ up: r.ok, status: r.status, modified: r.headers.get('last-modified'), html: await r.text() }), (e) => ({ up: false, error: e.message }));
  const ms = Math.round(performance.now() - t), title = page.html?.match(/<title>(.*?)<\/title>/)?.[1];
  const pck = page.up ? await fetch(new URL('index.pck', PAGE), { method: 'HEAD', signal: AbortSignal.timeout(15_000) }).then((r) => ({ up: r.ok, mb: Math.round(Number(r.headers.get('content-length')) / 1e5) / 10 }), () => ({ up: false })) : null;
  const [health, v, net] = await Promise.all([
    fetch(`${api.base}/healthz`, { signal: AbortSignal.timeout(10_000) }).then(async (r) => (r.ok ? (await r.text()).trim() : `status ${r.status}`), (e) => `no answer: ${e.message}`),
    protocol(api.ws, new URL(PAGE).origin),
    published('game/net/net.gd').catch((e) => ({ error: e.message })),
  ]);
  const wants = net.text ? Number(net.text.match(/const PROTO := (\d+)/)?.[1]) : null, problems = [];
  if (!page.up) problems.push('the page is not up');
  if (pck && !pck.up) problems.push('the file of the game (index.pck) is not there');
  if (!health.startsWith('ok')) problems.push('the server is not up');
  if (v === null) problems.push('the server did not tell its protocol');
  if (wants && v && wants !== v) problems.push(`the page speaks protocol ${wants} and the server ${v}: players see "load the page again"`);
  return {
    verdict: problems.length ? 'fault' : wants ? 'good' : 'good, but the protocol of the page is unknown', problems,
    page: { url: PAGE, up: page.up, status: page.status, ms, title, modified: page.modified, game_mb: pck?.mb, commit: net.commit, title_of_release: net.title, protocol: wants, unknown: net.error },
    server: { url: api.base, health, protocol: v, this_tool: WORLD.proto },
    ...(v && v !== WORLD.proto && { tool_is_old: 'run "bun tools/mcp/world_data.mjs <server repository>", else no bot can join' }),
  };
}
