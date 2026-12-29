// The test rooms: on a private server of this computer (the default) or one small room on the live host. A private server is the release binary of the
// version that the live host runs, with a token, a port and a folder of its own; it ends with its room and with this program.
import { spawn } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, openSync, readFileSync, readdirSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { Api, PAGE, Problem, scrub } from './api.mjs';
import { ROOT } from './world.mjs';

const CACHE = process.env.K16_MCP_CACHE || join(homedir(), '.cache/k16/server'), KEPT = 3;

/** The repository of the server: K16_SERVER_REPO, else beside this one (also beside the main checkout of a worktree). */
export function serverRepo() {
  const at = [process.env.K16_SERVER_REPO, join(ROOT, '../kalkune-16-server')].find((d) => d && existsSync(join(d, 'Cargo.toml')));
  if (!at) throw new Problem('The repository of the server is not here. Clone edgarMeinart/kalkune-16-server beside this one, or set K16_SERVER_REPO.');
  return at;
}

/** The documents and data of the server as they are on its main branch: the files of the checkout can be old. */
let kept;
export function serverFiles() {
  if (kept) return kept;
  const repo = serverRepo(), git = (...args) => Bun.spawnSync(['git', '-C', repo, ...args], { stdin: 'ignore', stderr: 'ignore' }), at = git('rev-parse', '--verify', '--quiet', 'origin/main');
  if (!at.success) return (kept = repo);
  const dir = join(CACHE, `files-${at.stdout.toString().trim().slice(0, 12)}`);
  if (!existsSync(dir)) {
    const tar = git('archive', 'origin/main', 'README.md', 'CHANGELOG.md', 'data'), work = `${dir}.${process.pid}`;
    mkdirSync(work, { recursive: true });
    if (!tar.success || !Bun.spawnSync(['tar', '-xf', '-', '-C', work], { stdin: tar.stdout }).success) { rmSync(work, { recursive: true, force: true }); return (kept = repo); }
    for (const old of readdirSync(CACHE).filter((d) => /^files-[0-9a-f]{12}$/.test(d))) rmSync(join(CACHE, old), { recursive: true, force: true });
    renameSync(work, dir);
  }
  return (kept = dir);
}

/** The queue of the agents of this computer (AGENTS.md section 3), or null where there is none. */
export function queue() {
  if (process.env.K16_AGENT_QUEUE) return process.env.K16_AGENT_QUEUE;
  const up = dirname(ROOT), found = existsSync(up) ? readdirSync(up).filter((d) => d.startsWith('kalkune-16')).map((d) => join(up, d, 'tools/agent_queue.py')).find(existsSync) : null;
  return found ?? null;
}

export async function run(cmd, { cwd, ms = 60_000, env } = {}) {
  let p;
  try {
    p = Bun.spawn(cmd, { cwd, env: { ...process.env, ...env }, stdin: 'ignore', stdout: 'pipe', stderr: 'pipe', timeout: ms });
  } catch {
    throw new Problem(`The program "${cmd[0]}" is not installed here.`);
  }
  const [out, err, code] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text(), p.exited]);
  return { out, err, code };
}

const freePort = () => { const s = Bun.serve({ port: 0, hostname: '127.0.0.1', fetch: () => new Response() }), { port } = s; s.stop(true); return port; };

export class Rooms {
  /** `released` tells the commit of the last good release of the server, for a server that does not know its own. */
  constructor(live, released = async () => null) {
    this.live = live;
    this.released = released;
    this.list = new Map();      // the rooms of this program: id -> { id, api, join, where, server?, ends }
    this.builds = new Map();
  }

  // ---- the binary

  /** The path of the release binary of commit `sha`, or `{building}` while cargo makes it in the background. */
  async binary(version) {
    if (process.env.K16_SERVER_BIN) return { path: process.env.K16_SERVER_BIN, version: 'K16_SERVER_BIN' };
    if (!/^[\w][\w./-]*$/.test(version)) throw new Problem(`"${version}" is no commit, branch or tag.`);
    const repo = serverRepo(), parse = await run(['git', '-C', repo, 'rev-parse', '--verify', '--quiet', `${version}^{commit}`]);
    let sha = parse.out.trim();
    if (!sha) {
      await run(['git', '-C', repo, 'fetch', '--quiet', 'origin']);
      sha = (await run(['git', '-C', repo, 'rev-parse', '--verify', '--quiet', `${version}^{commit}`])).out.trim();
    }
    if (!sha) throw new Problem(`The repository of the server has no commit "${version}". Give version=origin/main or a commit, or set K16_SERVER_BIN to a binary.`);
    const path = join(CACHE, sha.slice(0, 12), 'k16-server');
    if (existsSync(path)) return { path, version: sha.slice(0, 12) };
    let b = this.builds.get(sha);
    if (b?.failed) { this.builds.delete(sha); throw new Problem(`The build of ${sha.slice(0, 12)} failed: ${b.failed}`); }
    if (!b) {
      b = { since: Date.now() };
      this.builds.set(sha, b);
      this.build(repo, sha, path).then(() => this.builds.delete(sha), (e) => { b.failed = e.message; });
    }
    return { building: sha.slice(0, 12), since_s: Math.round((Date.now() - b.since) / 1000) };
  }

  async build(repo, sha, path) {
    const work = mkdtempSync(join(tmpdir(), 'k16-build-'));
    try {
      const tar = join(work, 'src.tar');
      const got = await run(['git', '-C', repo, 'archive', '-o', tar, sha]);
      if (got.code) throw new Error(got.err.slice(-300));
      await run(['tar', '-xf', tar, '-C', work]);
      // one folder for all versions: only the first build is long
      const cargo = ['cargo', 'build', '--release', '--locked', '--manifest-path', join(work, 'Cargo.toml'), '--target-dir', join(CACHE, 'target')], q = queue();
      const { code, err } = await run(q ? ['python3', q, 'run', 'heavy', '--as', `mcp-${process.pid}`, '--why', 'server of a test room', '--max', '1500', '--', ...cargo] : cargo, { ms: 1_800_000, env: { K16_BUILD: sha.slice(0, 12) } });
      if (code) throw new Error(code === 75 ? 'the queue of the agents is full: try again in some minutes' : err.slice(-600));
      mkdirSync(dirname(path), { recursive: true });
      await Bun.write(`${path}.new`, Bun.file(join(CACHE, 'target/release/k16-server')));
      await run(['chmod', '755', `${path}.new`]);
      renameSync(`${path}.new`, path);
      const old = readdirSync(CACHE).filter((d) => /^[0-9a-f]{12}$/.test(d)).map((d) => join(CACHE, d)).sort((a, b) => Bun.file(join(b, 'k16-server')).lastModified - Bun.file(join(a, 'k16-server')).lastModified);
      for (const d of old.slice(KEPT)) rmSync(d, { recursive: true, force: true });
    } finally {
      rmSync(work, { recursive: true, force: true });
    }
  }

  // ---- a private server

  async serve(path, { war, env = {} }) {
    const dir = mkdtempSync(join(tmpdir(), 'k16-room-')), port = freePort(), pagePort = freePort(), token = randomBytes(32).toString('hex'), log = join(dir, 'server.log');
    if (war) writeFileSync(join(dir, 'war.json'), war, { mode: 0o600 });
    const fd = openSync(log, 'a');
    // the shell ends the server when its input closes: also when this program is killed
    const child = spawn('sh', ['-c', '"$0" & p=$!; cat > /dev/null; kill $p; wait $p', path], {
      stdio: ['pipe', fd, fd],
      // no key of a model and nothing else of this environment
      env: {
        PATH: process.env.PATH, HOME: dir, TZ: process.env.TZ ?? '', K16_ADDR: `127.0.0.1:${port}`, K16_DATA_DIR: dir, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off',
        K16_ORIGINS: `http://127.0.0.1:5173,http://127.0.0.1:${pagePort},${new URL(PAGE).origin}`, ...env,
        K16_ADMIN_TOKEN_SHA256: createHash('sha256').update(token).digest('hex'),
      },
    });
    const server = { child, dir, port, pagePort, api: new Api(`http://127.0.0.1:${port}`, token) };
    server.end = () => { child.stdin.end(); setTimeout(() => rmSync(dir, { recursive: true, force: true }), 3000).unref(); };
    for (let k = 0; k < 100; k++) {
      await Bun.sleep(100);
      const up = await fetch(`http://127.0.0.1:${port}/healthz`).then((r) => r.ok, () => false);
      if (up) return server;
    }
    const tail = scrub(readFileSync(log, 'utf8').slice(-600));
    server.end();
    throw new Problem(`The private server did not start in 10 s. Its last lines: ${tail || 'none'}`);
  }

  // ---- rooms

  async create({ where = 'local', world = 'war', minutes = 15, seed, version, env }) {
    if (where === 'live') {
      if (env) throw new Problem('env is only for where=local: the live server keeps its settings.');
      return this.open(this.live, { where, world, minutes, seed });
    }
    let run = version, war = null;
    const fixed = !!process.env.K16_SERVER_BIN;
    if (!run && !fixed) {
      // the version that the players have; without a token the newest main
      run = await this.live.get('status').then((s) => s.version, () => null);
      if (!/^[0-9a-f]{7,40}$/.test(run ?? '')) run = await this.released().catch(() => null) ?? 'origin/main';
    }
    const bin = await this.binary(run);
    if (bin.building) return { building: bin.building, since_s: bin.since_s, next: 'cargo builds the server of this version, about 2 to 6 minutes, once for each version. Call room_create again with the same arguments.' };
    if (world === 'war') {
      // exactly the text of war.json
      war = await (await this.live.fetch('GET', 'state', { query: { path: 'war' } })).text();
    }
    const server = await this.serve(bin.path, { war, env });
    try {
      return { ...await this.open(server.api, { where, world, minutes, seed }, server), version: bin.version };
    } catch (e) {
      server.end();
      throw e;
    }
  }

  async open(api, { where, world, minutes, seed }, server) {
    const r = await api.post('test/rooms', { scenario: world, minutes, ...(seed !== undefined && { seed }) });
    const id = String(r.room), room = { id, api, join: r.join ?? id, where, world, server, ends: Date.now() + minutes * 60_000 };
    // two private servers can both have a room with the same number
    room.key = this.list.has(id) ? `${id}-${server?.port ?? 'live'}` : id;
    this.list.set(room.key, room);
    if (server) (room.timer = setTimeout(() => this.forget(room.key), minutes * 60_000 + 30_000)).unref();
    return { room: room.key, where, world, minutes, next: 'room_do changes the room, bot_join sends a player, room_close ends it.' };
  }

  /** The room `key` of an agent. A live room of another run of this program is found on the server. */
  async find(key) {
    const known = this.list.get(key);
    if (known) return known;
    const rooms = await this.live.get('test/rooms').then((r) => r.rooms ?? [], () => []), r = rooms.find((x) => String(x.room) === key);
    if (!r) throw new Problem(`There is no test room "${key}". room_list has the open ones, room_create makes one.`);
    const room = { id: key, key, api: this.live, join: r.join ?? key, where: 'live' };
    this.list.set(key, room);
    return room;
  }

  async all() {
    const own = [...this.list.values()].map((r) => ({ room: r.key, where: r.where, world: r.world, ends_in_s: r.ends && Math.max(0, Math.round((r.ends - Date.now()) / 1000)) }));
    const live = await this.live.get('test/rooms').then((r) => ({ live: r.rooms ?? r }), (e) => ({ live_error: e.message }));
    return { rooms: own, ...live, builds: [...this.builds].map(([sha, b]) => ({ version: sha.slice(0, 12), since_s: Math.round((Date.now() - b.since) / 1000), failed: b.failed })) };
  }

  forget(key) {
    const room = this.list.get(key);
    if (!room) return;
    clearTimeout(room.timer);
    this.list.delete(key);
    room.server?.end();
  }

  async close(key) {
    const room = await this.find(key);
    try { await room.api.del(`test/rooms/${encodeURIComponent(room.id)}`); } finally { this.forget(key); }
    return { closed: key };
  }

  /** At the end of this program: no private server stays, and no room on the live host. */
  async end() {
    const rooms = [...this.list.values()];
    await Promise.all(rooms.filter((r) => r.where === 'live').map((r) => r.api.del(`test/rooms/${encodeURIComponent(r.id)}`).catch(() => {})));
    for (const r of rooms) this.forget(r.key);
  }
}
