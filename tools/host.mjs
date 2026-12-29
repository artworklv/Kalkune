// build/web as GitHub Pages gives it to a player: all answers share one line of `mbit` Mbit/s, each waits `delay` ms, what gets smaller is
// packed with gzip, and a file has the ETag of its release. `release()` = a new release: each ETag changes, also that of a file with the same bytes.
// GitHub lets a browser keep a file for 10 minutes without a question. Here it asks at once, as at a visit on another day.
import { existsSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

const PART = 65536, LEAD = 20;      // bytes of one step; ms that a connection may be ahead of the line

export function host(root, { mbit, delay = 40, port = 0 }) {
  const packed = new Map(), perMs = mbit * 125;
  let free = 0, version = 1, sent = {};
  const read = (file) => {
    if (!packed.has(file)) {
      const raw = readFileSync(file), small = Bun.gzipSync(raw, { level: 6 });
      packed.set(file, small.length < raw.length ? { body: small, gzip: true } : { body: raw, gzip: false });
    }
    return packed.get(file);
  };
  for (const file of new Bun.Glob('**/*').scanSync({ cwd: root })) if (!file.endsWith('.ogg')) read(join(root, file));      // not while a visit runs
  /** Waits until `n` bytes are through the line that all share. */
  const pass = async (n) => {
    free = Math.max(free, performance.now()) + n / perMs;
    const wait = free - performance.now();
    if (wait > LEAD) await Bun.sleep(wait);
  };
  const server = Bun.serve({
    port, hostname: '127.0.0.1', idleTimeout: 120,
    async fetch(req) {
      const path = decodeURIComponent(new URL(req.url).pathname), file = join(root, path === '/' ? '/index.html' : path);
      await Bun.sleep(delay);
      if (!existsSync(file) || !statSync(file).isFile()) return new Response('no', { status: 404 });
      const { body, gzip } = read(file), etag = `W/"${version}-${body.length}"`, headers = { etag, 'cache-control': 'max-age=0', 'content-type': Bun.file(file).type, ...(gzip && { 'content-encoding': 'gzip' }) };
      if (req.headers.get('if-none-match') === etag) return new Response(null, { status: 304, headers });
      let at = 0;
      return new Response(new ReadableStream({
        async pull(c) {
          const part = body.subarray(at, at += PART);
          sent[path] = (sent[path] ?? 0) + part.length;
          await pass(part.length);
          c.enqueue(part);
          if (at >= body.length) c.close();
        },
      }), { headers });
    },
  });
  return { port: server.port, stop: (now) => server.stop(now), release() { version++; },
    /** What went out since the last question: { path: bytes }. */
    sent() { const all = sent; sent = {}; return all; } };
}
