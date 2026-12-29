// The files of the page by their content. GitHub Pages gives each file a new ETag at each release and lets a browser keep it for 10 minutes, so
// a visit after a release loaded 156 MB again, although nearly all bytes were the same. The build writes files.json (tools/hashes.mjs):
// { path: [SHA-256, bytes] }. A file with a known hash comes from the cache of the page (Cache API, https only), else from the host.
//
// Only whole and right files go in: the hash of what came is compared first, so a broken download, or a file of another release while a new one goes
// out, is never kept. A name is a hash: an old page and a new one can work at the same time. Without files.json, without the cache or with a full
// disk all is as before.
const LIST = 'files.json', NAME = 'kalkune files ';
const TYPES = { wasm: 'application/wasm', js: 'text/javascript', json: 'application/json' };

const hex = (buffer) => Array.from(new Uint8Array(buffer), (b) => b.toString(16).padStart(2, '0')).join('');

/**
 * @param {object} o
 * @param {string} o.base      the directory of the page
 * @param {(url: string, how: object) => Promise<Response>} o.fetch
 * @param {boolean} o.first    this is the page itself: it asks the host if the list is new, its workers take that answer
 */
export function createKept({ base, fetch, first = false, caches = globalThis.caches, digest = (b) => crypto.subtle.digest('SHA-256', b) }) {
  const home = new URL('.', base).href, name = NAME + new URL(home).pathname;
  let full = false;
  const cache = caches ? caches.open(name).catch(() => null) : Promise.resolve(null);
  const list = !caches ? Promise.resolve({}) : fetch(home + LIST, { cache: first ? 'no-cache' : 'default', signal: AbortSignal.timeout(8000) })
    .then((r) => (r.ok ? r.json() : {})).catch(() => ({}));
  const entry = async (url) => (url.startsWith(home) ? (await list)[url.slice(home.length).split(/[?#]/)[0]] ?? null : null);
  const at = (hash) => `${home}@/${hash}`;

  async function clean() {
    const c = await cache, known = new Set(Object.values(await list).map(([hash]) => hash));
    if (!c || !known.size) return 0;      // without the list nobody knows what is old
    const old = (await c.keys()).filter((r) => !known.has(r.url.split('/').pop()));
    for (const r of old) await c.delete(r);
    return old.length;
  }

  return {
    /** Does the list have this file? */
    knows: async (url) => !!await entry(url),
    /** The answer with the bytes of this file, null = ask the host. */
    async find(url) {
      try {
        const e = await entry(url), c = e && await cache;
        return (c && await c.match(at(e[0]))) || null;
      } catch { return null; }
    },
    /** `bytes` came from the host: 'kept', 'full' (right, but there is no place), 'other' (these are not the bytes of the list), 'unknown'. They are kept beside the page: nobody waits. */
    async keep(url, bytes) {
      const e = await entry(url);
      if (!e) return 'unknown';
      if (bytes.byteLength !== e[1]) return 'other';
      try {
        // both take their copy at once: the caller can give the bytes away
        const sum = digest(bytes), body = new Blob([bytes]);
        if (hex(await sum) !== e[0]) return 'other';
        const c = await cache;
        if (!c || full) return 'full';
        const put = () => c.put(at(e[0]), new Response(body, { headers: { 'content-type': TYPES[url.split('.').pop()] ?? 'application/octet-stream', 'content-length': String(e[1]) } }));
        this.last = put().catch(async () => { await clean(); await put(); }).catch(() => { full = true; });
        return 'kept';
      } catch { return 'full'; }
    },
    /** Takes out what is not in the list of this release. */
    clean: () => clean().catch(() => 0),
    /** For the tests: the last write. */
    last: Promise.resolve(),
  };
}

/** The same `fetch` for the engine, which reads its own files: what the store has comes from there, the rest goes in when it is whole. `seen({ url, bytes, from, to, kept })` hears of each file. */
export function stored(fetch, kept, seen = () => {}) {
  return async (ask, how) => {
    const url = new URL(typeof ask === 'string' ? ask : ask.url ?? ask, globalThis.document?.baseURI).href, from = Date.now();
    if (how?.method && how.method !== 'GET') return fetch(ask, how);
    const has = await kept.find(url);
    if (has) { seen({ url, bytes: +has.headers.get('content-length') || 0, from, to: Date.now(), kept: true }); return has; }
    const known = await kept.knows(url), res = await fetch(ask, known ? { ...how, cache: 'no-cache' } : how);
    if (!known || !res.ok || !res.body) return res;
    const parts = [], packed = +res.headers.get('content-length');
    let got = 0;
    const body = res.body.pipeThrough(new TransformStream({
      transform(part, c) { parts.push(part.slice()); got += part.length; c.enqueue(part); },
      async flush() {
        seen({ url, bytes: packed || got, from, to: Date.now(), kept: false });
        const all = new Uint8Array(got);
        let n = 0;
        for (const p of parts) { all.set(p, n); n += p.length; }
        parts.length = 0;
        kept.keep(url, all);
      },
    }));
    return new Response(body, { status: res.status, headers: res.headers });
  };
}
