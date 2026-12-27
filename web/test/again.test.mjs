import { expect, test } from 'bun:test';
import { createGet, patient, wish } from '../src/again.js';
import { createEarly, steady } from '../src/crew.js';
import { createSounds } from '../src/sounds.js';

const text = (b) => new TextDecoder().decode(b);
/** A real server: `plan` = for each path the list of its answers, the last one again and again. */
function host(plan) {
  const asked = [];
  let now = 0, most = 0;
  const server = Bun.serve({
    port: 0,
    async fetch(req) {
      const path = new URL(req.url).pathname, n = asked.filter((p) => p === path).length, list = plan[path] ?? [404];
      asked.push(path);
      most = Math.max(most, ++now);
      await Bun.sleep(5);
      now--;
      const a = list[Math.min(n, list.length - 1)];
      return typeof a === 'number' ? new Response('no', { status: a, headers: a === 429 ? { 'retry-after': '3' } : {} }) : typeof a === 'function' ? a() : new Response(a);
    },
  });
  return { url: (p) => `http://127.0.0.1:${server.port}${p}`, asked, most: () => most, [Symbol.dispose]() { server.stop(true); } };
}
const naps = () => { const list = []; return { list, sleep: async (ms) => { list.push(ms); } }; };

test('a file comes after 503, after a broken answer and after the time that the host names', async () => {
  using h = host({ '/a': [503, 'broken', 429, 'here'] });
  const cut = async (...how) => {
    const res = await fetch(...how);
    return h.asked.length === 2 ? new Response(new ReadableStream({ pull(c) { c.error(new Error('cut')); } })) : res;
  };
  const { list, sleep } = naps();
  expect(text(await createGet({ fetch: cut, sleep, random: () => 0.5 })(h.url('/a')))).toBe('here');
  expect(h.asked.length).toBe(4);
  expect(list).toEqual([500, 1000, 3000]);
});

test('a file in many parts is whole, with and without somebody who listens', async () => {
  const bytes = Uint8Array.from({ length: 3e6 }, (_, i) => i % 251), told = [];
  using h = host({ '/big': [() => new Response(new ReadableStream({ async start(c) { for (let i = 0; i < 3e6; i += 1e6) { c.enqueue(bytes.slice(i, i + 1e6)); await Bun.sleep(5); } c.close(); } }))] });
  const get = createGet();
  expect(new Uint8Array(await get(h.url('/big')))).toEqual(bytes);
  expect(new Uint8Array(await get(h.url('/big'), { told: (n) => told.push(n) }))).toEqual(bytes);
  expect(told.length).toBeGreaterThan(1);
  expect(told.at(-1)).toBe(3e6);
});

test('a 404 is final, a host that never answers well ends after its tries, with the address in the fault', async () => {
  using h = host({ '/down': [500] });
  const get = createGet({ sleep: naps().sleep });
  await expect(get(h.url('/none'))).rejects.toThrow('/none: 404');
  await expect(get(h.url('/down'), { tries: 3 })).rejects.toThrow('/down: 500');
  expect(h.asked).toEqual(['/none', '/down', '/down', '/down']);
});

test('a link that brings nothing is asked for again', async () => {
  let n = 0;
  const get = createGet({ stall: 20, sleep: naps().sleep, fetch: (_, { signal }) => (n++ ? Promise.resolve(new Response('ok')) : new Promise((_, no) => signal.addEventListener('abort', () => no(signal.reason)))) });
  expect(text(await get('x'))).toBe('ok');
});

test('not more files at one time than the limit, and a pause holds no place', async () => {
  using h = host(Object.fromEntries(Array.from({ length: 30 }, (_, i) => [`/${i}`, i % 3 ? ['x'] : [503, 'x']])));
  const get = createGet({ most: 4, sleep: () => Bun.sleep(1) });
  await Promise.all(Array.from({ length: 30 }, (_, i) => get(h.url(`/${i}`))));
  expect(h.most()).toBeLessThanOrEqual(4);
  expect(h.asked.length).toBe(40);
});

test('the engine gets its answer after 503, and a 404 at once', async () => {
  using h = host({ '/index.pck': [503, 502, 'pck'] });
  const f = patient(fetch, { sleep: naps().sleep });
  expect(await (await f(h.url('/index.pck'))).text()).toBe('pck');
  expect((await f(h.url('/none'))).status).toBe(404);
});

test('the engine gets a whole file when the link breaks in the middle', async () => {
  const bytes = Uint8Array.from({ length: 1000 }, (_, i) => i % 251);
  let n = 0;
  const cut = async () => {
    const end = [300, 150, 1000][n++], parts = [bytes.slice(0, 100), bytes.slice(100, end)];
    return new Response(new ReadableStream({ pull(c) { const p = parts.shift(); if (p) c.enqueue(p); else if (end < 1000) c.error(new TypeError('network error')); else c.close(); } }), { headers: { 'content-type': 'application/wasm' } });
  };
  const res = await patient(cut, { sleep: naps().sleep })('index.wasm');
  expect(res.headers.get('content-type')).toBe('application/wasm');
  expect(new Uint8Array(await res.arrayBuffer())).toEqual(bytes);
  expect(n).toBe(3);
});

test('Retry-After as seconds and as a date', () => {
  expect(wish('7')).toBe(7000);
  expect(wish('Thu, 01 Jan 1970 00:01:00 GMT', 50000)).toBe(10000);
  expect(wish(null)).toBe(0);
});

test('a worker whose script did not come is made again with the same messages; a fault in its code is no reason', async () => {
  const made = [], make = () => { const w = { got: [], postMessage(m) { this.got.push(m); } }; made.push(w); return w; };
  const w = steady('w.js', make, { sleep: async () => {} }), heard = [];
  w.onmessage = ({ data }) => heard.push(data);
  w.postMessage(1);
  w.postMessage(2);
  await made[0].onerror({});
  expect(made[1].got).toEqual([1, 2]);
  made[1].onmessage({ data: 'yes' });
  await made[1].onerror({ message: 'x is not defined' });
  w.postMessage(3);
  expect(made.length).toBe(2);
  expect(made[1].got).toEqual([1, 2, 3]);
  expect(heard).toEqual(['yes']);
});

test('the files of the start wait for the site, keep their order, and one that is needed now begins now', () => {
  const begun = [], ends = {}, got = [];
  const early = createEarly((key, done) => { begun.push(key); ends[key] = done; }, { atOnce: 2 });
  early.begin(['a', 'b', 'c', 'd']);
  expect(begun).toEqual([]);
  expect(early.take('d', (r) => got.push(r))).toBe(true);
  early.go();
  expect(begun).toEqual(['d', 'a']);
  ends.a('A');
  expect(begun).toEqual(['d', 'a', 'b']);
  expect(early.take('a', (r) => got.push(r))).toBe(true);
  expect(early.take('a', () => {})).toBe(false);      // taken: the next one asks the network
  ends.d('D');
  expect(got).toEqual(['A', 'D']);
  expect(early.take('other', () => {})).toBe(false);
});

test('a sound is a part of its pack: one request for all of them, and a new one after a fault', async () => {
  using h = host({ '/sfx/packs.json': [JSON.stringify({ packs: ['p.bin'], files: { 'a.ogg': [0, 0, 2], 'b.ogg': [0, 2, 3] } })], '/sfx/p.bin': [404, 'aabbb'] });
  const read = createSounds({ dir: h.url('/sfx'), get: createGet({ sleep: naps().sleep }) });
  await expect(read('a.ogg')).rejects.toThrow('404');
  expect((await Promise.all([read('a.ogg'), read('b.ogg')])).map(text)).toEqual(['aa', 'bbb']);
  expect(h.asked.filter((p) => p === '/sfx/p.bin').length).toBe(2);
  await expect(read('c.ogg')).rejects.toThrow('not in the packs');
});
