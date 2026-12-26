// The territory away from the thread of the game: territory/store.js builds what loader.js asks for.
import { createStore } from './territory/store.js';

const STALL_MS = 15000;      // a host that sends nothing for so long is a fault: the load must not keep its place for minutes
const dropped = new Set();
let store = null;

async function get(url) {
  const stop = new AbortController();
  let timer;
  const alive = () => { clearTimeout(timer); timer = setTimeout(() => stop.abort(new Error(`nothing for ${STALL_MS / 1000} s`)), STALL_MS); };
  try {
    alive();
    const res = await fetch(url, { signal: stop.signal });
    if (!res.ok) throw new Error(`${res.status}`);
    const parts = [];
    let n = 0;
    for (const reader = res.body.getReader(); ;) {
      alive();
      const { done, value } = await reader.read();
      if (done) break;
      parts.push(value);
      n += value.length;
    }
    const out = new Uint8Array(n);
    n = 0;
    for (const p of parts) { out.set(p, n); n += p.length; }
    return out.buffer;
  } catch (e) {
    throw new Error(`${url}: ${e?.message ?? e}`);
  } finally {
    clearTimeout(timer);
  }
}

self.onmessage = async ({ data: { id, name, models, host, drop } }) => {
  if (drop) { dropped.add(drop); return; }
  try {
    store ??= createStore({ models, host, get });
    const bytes = await store.build(name);
    if (!dropped.has(id)) self.postMessage({ id, bytes }, [bytes]);
  } catch (e) {
    if (!dropped.has(id)) self.postMessage({ id, error: String(e?.message ?? e) });
  }
  dropped.delete(id);
};
