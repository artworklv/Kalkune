// Files from a host that is sometimes busy. GitHub Pages answers 503 when a page asks for hundreds of files at one time, and one
// lost answer was a model or a sound less for the whole visit. So each file is asked for again after 5xx, 408, 429, a broken link
// and a link that brings nothing for STALL ms: after a growing pause of random length, or after the time that the host names
// (Retry-After). Another 4xx is final. Not more than MOST files of one thread are on their way at one time.
const MOST = 6, STALL = 15000, FIRST = 500, LONGEST = 30000;
const busy = (status) => status >= 500 || status === 408 || status === 429;

/** ms that the host asks to wait, 0 without a wish. */
export function wish(header, now = Date.now()) {
  if (!header) return 0;
  const s = +header, ms = Number.isNaN(s) ? Date.parse(header) - now : s * 1000;
  return ms > 0 ? Math.min(ms, 120000) : 0;
}

export function createGet({ fetch = (...a) => globalThis.fetch(...a), sleep = (ms) => new Promise((ok) => { setTimeout(ok, ms); }), random = Math.random, most = MOST, stall = STALL, kept = null, seen = () => {} } = {}) {
  let running = 0;
  const queue = [];
  const enter = () => (running < most ? (running++, null) : new Promise((ok) => { queue.push(ok); }));
  const leave = () => { const next = queue.shift(); if (next) next(); else running--; };

  async function once(url, told, cache) {
    const stop = new AbortController(), from = Date.now();
    let timer;
    const alive = () => { clearTimeout(timer); timer = setTimeout(() => stop.abort(new Error(`nothing for ${stall / 1000} s`)), stall); };
    try {
      alive();
      const res = await fetch(url, { signal: stop.signal, ...(cache && { cache }) });
      if (!res.ok) throw Object.assign(new Error(`${res.status}`), { final: !busy(res.status), wait: wish(res.headers.get('retry-after')) });
      const total = +res.headers.get('content-length'), parts = [];
      let got = 0;
      for (const reader = res.body.getReader(); ;) {
        alive();
        const { done, value } = await reader.read();
        if (done) break;
        parts.push(value);
        got += value.length;
        told?.(got, total);
      }
      seen({ url, bytes: total || got, from, to: Date.now(), kept: false });
      if (parts.length === 1 && parts[0].byteLength === parts[0].buffer.byteLength) return parts[0].buffer;
      const out = new Uint8Array(got);
      got = 0;
      for (const p of parts) { out.set(p, got); got += p.length; }
      return out.buffer;
    } finally {
      clearTimeout(timer);
    }
  }

  /** The bytes that the page has from an earlier visit (kept.js), or null. */
  async function own(url, told) {
    const from = Date.now(), has = await kept.find(url), bytes = await has?.arrayBuffer().catch(() => null);
    if (!bytes || bytes.byteLength !== +has.headers.get('content-length')) return null;
    told?.(bytes.byteLength, bytes.byteLength);
    seen({ url, bytes: bytes.byteLength, from, to: Date.now(), kept: true });
    return bytes;
  }

  /** The bytes of `url`. `tries` = how often it asks at most; `told(got, total)` hears how much is here (`total` = 0 or the packed size). */
  return async function get(url, { tries = 7, told = null } = {}) {
    const has = kept && await own(url, told);
    if (has) return has;
    let cache = kept && await kept.knows(url) ? 'no-cache' : '';      // the browser may have the file of the release before
    for (let n = 1; ; n++) {
      let wait;
      await enter();      // a file that waits for its next try holds no place
      try {
        const bytes = await once(url, told, cache);
        // not the bytes of this release: a broken file, or a release goes out just now. Once more, and then it is good as it is
        if (cache !== 'no-cache' || await kept.keep(url, bytes) !== 'other') return bytes;
        cache = 'reload';
        n--;
        continue;
      } catch (e) {
        if (e?.final || n >= tries) throw new Error(`${url}: ${e?.message ?? e}`);
        wait = Math.max(e?.wait ?? 0, Math.min(LONGEST, FIRST * 2 ** (n - 1)) * (0.5 + random()));
      } finally {
        leave();
      }
      await sleep(wait);
    }
  };
}

/**
 * For the engine, which reads the answer by itself: the same `fetch`, with the same patience. When the link breaks in the middle, the
 * file is asked for again and the bytes that the engine has already are left out.
 */
export function patient(fetch, { sleep = (ms) => new Promise((ok) => { setTimeout(ok, ms); }), random = Math.random, tries = 7, stall = STALL } = {}) {
  const pause = (n, wait = 0) => sleep(Math.max(wait, Math.min(LONGEST, FIRST * 2 ** (n - 1)) * (0.5 + random())));
  async function answer(how) {
    for (let n = 1; ; n++) {
      let res = null, fault = null;
      try { res = await fetch(...how); } catch (e) { if (e?.name === 'AbortError') throw e; fault = e; }
      if ((res && !busy(res.status)) || n >= tries) { if (fault) throw fault; return res; }
      await pause(n, wish(res?.headers.get('retry-after')));
    }
  }
  // a link that is dead without an end: a new one
  const read = (reader) => {
    let timer;
    const late = new Promise((_, no) => { timer = setTimeout(() => { no(new Error(`nothing for ${stall / 1000} s`)); reader.cancel().catch(() => {}); }, stall); });
    return Promise.race([reader.read(), late]).finally(() => clearTimeout(timer));
  };
  return async (...how) => {
    const first = await answer(how);
    if (!first.ok || !first.body) return first;
    let reader = first.body.getReader(), got = 0, skip = 0, broken = 0;
    const body = new ReadableStream({
      async pull(c) {
        for (;;) {
          try {
            let { done, value } = await read(reader);
            if (done) { c.close(); return; }
            const old = Math.min(skip, value.length);
            skip -= old;
            value = value.subarray(old);
            if (!value.length) continue;
            got += value.length;
            c.enqueue(value);
            return;
          } catch (e) {
            if (e?.name === 'AbortError' || ++broken >= tries) { c.error(e); return; }
            await pause(broken);
            const next = await answer(how).catch(() => null);
            if (!next?.ok) { c.error(e); return; }
            reader = next.body.getReader();
            skip = got;
          }
        }
      },
      cancel: (why) => reader.cancel(why),
    });
    return new Response(body, { status: first.status, headers: first.headers });
  };
}
