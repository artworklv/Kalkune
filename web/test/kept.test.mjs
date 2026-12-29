import { expect, test } from 'bun:test';
import { createGet } from '../src/again.js';
import { createKept, stored } from '../src/kept.js';
import { createStages, traffic } from '../src/stages.js';
import { clean } from '../src/faults.js';

const sha = (text) => new Bun.CryptoHasher('sha256').update(text).digest('hex');
const HOME = 'https://x.test/game/';
/** The Cache API of a browser, one for all pages of a test. */
function disk({ room = Infinity } = {}) {
  const all = new Map(), key = (r) => (typeof r === 'string' ? r : r.url);
  const cache = {
    match: async (r) => all.get(key(r))?.clone(),
    put: async (r, res) => { if (all.size >= room) throw new DOMException('full', 'QuotaExceededError'); all.set(key(r), res); },
    keys: async () => [...all.keys()].map((url) => ({ url })),
    delete: async (r) => all.delete(key(r)),
  };
  return { all, caches: { open: async () => cache }, hashes: () => [...all.keys()].map((u) => u.split('/').pop()) };
}
/** A host with one release: its list and its files. `asked` = [path, cache mode]. */
function release(files, list = files) {
  const asked = [], json = JSON.stringify(Object.fromEntries(Object.entries(list).map(([k, v]) => [k, [sha(v), v.length]])));
  const fetch = async (url, how = {}) => {
    const path = String(url).slice(HOME.length);
    if (path !== 'files.json') asked.push([path, how.cache ?? '']);
    const v = path === 'files.json' ? json : typeof files[path] === 'function' ? files[path]() : files[path];
    return v === undefined ? new Response('no', { status: 404 }) : new Response(v);
  };
  return { asked, fetch };
}
const page = (d, r) => { const kept = createKept({ base: `${HOME}index.html`, fetch: r.fetch, caches: d.caches, first: true }); return { kept, get: createGet({ fetch: r.fetch, kept, sleep: async () => {} }) }; };
const text = (b) => new TextDecoder().decode(b);

test('after a release only the file that changed comes from the host, and the old one goes away', async () => {
  const d = disk(), one = release({ 'a.glb': 'trees', 'b.glb': 'house' }), first = page(d, one);
  for (const f of ['a.glb', 'b.glb']) await first.get(HOME + f);
  await first.kept.last;
  const two = release({ 'a.glb': 'trees', 'b.glb': 'a new house' }), next = page(d, two);
  expect(text(await next.get(`${HOME}a.glb`))).toBe('trees');
  expect(text(await next.get(`${HOME}b.glb`))).toBe('a new house');
  await next.kept.last;
  expect(two.asked).toEqual([['b.glb', 'no-cache']]);
  // the old page is still open beside it
  expect(text(await first.get(`${HOME}b.glb`))).toBe('house');
  expect(await next.kept.clean()).toBe(1);
  expect(d.hashes().sort()).toEqual([sha('trees'), sha('a new house')].sort());
});

test('a broken file is asked for again and never kept', async () => {
  let n = 0;
  const d = disk(), r = release({ 'a.glb': () => (n++ ? 'whole' : 'whxle') }, { 'a.glb': 'whole' }), p = page(d, r);
  expect(text(await p.get(`${HOME}a.glb`))).toBe('whole');
  expect(r.asked).toEqual([['a.glb', 'no-cache'], ['a.glb', 'reload']]);
});

test('an old page takes the file of the new release, and does not keep it under the old name', async () => {
  const d = disk(), p = page(d, release({ 'a.glb': 'new one' }, { 'a.glb': 'old' }));
  expect(text(await p.get(`${HOME}a.glb`))).toBe('new one');
  await p.kept.last;
  expect(d.all.size).toBe(0);
});

test('a full disk, no cache or no list stop nothing', async () => {
  const full = page(disk({ room: 0 }), release({ 'a.glb': 'trees' }));
  expect(text(await full.get(`${HOME}a.glb`))).toBe('trees');
  await full.kept.last;
  expect(text(await page({ caches: null }, release({ 'a.glb': 'trees' })).get(`${HOME}a.glb`))).toBe('trees');
  const none = disk(), p = page(none, { fetch: async (url) => (url.endsWith('files.json') ? new Response('no', { status: 404 }) : new Response('trees')) });
  expect(text(await p.get(`${HOME}a.glb`))).toBe('trees');
  none.all.set(`${HOME}@/1`, new Response('x'));
  expect(await p.kept.clean()).toBe(0);      // without a list nothing is old
});

test('a full disk has place again when the files of older releases go', async () => {
  const d = disk({ room: 1 }), p = page(d, release({ 'a.glb': 'trees' }));
  d.all.set(`${HOME}@/${sha('old')}`, new Response('old'));
  await p.get(`${HOME}a.glb`);
  await p.kept.last;
  expect(d.hashes()).toEqual([sha('trees')]);
});

test('the engine gets its file with its kind, the second time without the host; half of a file is not kept', async () => {
  const d = disk(), r = release({ 'index.wasm': 'engine' }), told = [], open = () => page(d, r).kept;
  const kept = open();
  expect(await (await stored(r.fetch, kept, (f) => told.push(f.kept))(`${HOME}index.wasm`)).text()).toBe('engine');
  await Bun.sleep(5);
  await kept.last;
  const again = await stored(r.fetch, open(), (f) => told.push(f.kept))(`${HOME}index.wasm`);
  expect([again.headers.get('content-type'), await again.text(), r.asked.length, told]).toEqual(['application/wasm', 'engine', 1, [false, true]]);
  const other = disk(), cut = release({ 'index.wasm': () => new ReadableStream({ start(c) { c.enqueue(new TextEncoder().encode('eng')); c.close(); } }) }, { 'index.wasm': 'engine' }), k = page(other, cut).kept;
  await (await stored(cut.fetch, k)(`${HOME}index.wasm`)).text();
  await Bun.sleep(5);
  expect(other.all.size).toBe(0);
});

test('the network counts time once for files side by side, and the line of a slow visit fits into a report', () => {
  expect(traffic([{ bytes: 2e6, from: 0, to: 3000 }, { bytes: 1e6, from: 1000, to: 2000 }, { bytes: 1e6, from: 5000, to: 6000 }, { bytes: 9e6, from: 0, to: 9000, kept: true }])).toEqual([4, 4, 9]);
  const doc = Object.assign(new EventTarget(), { hidden: true });
  let now = 0;
  const s = createStages({ page: doc, now: () => now });
  now = 5000; doc.hidden = false; doc.dispatchEvent(new Event('visibilitychange'));
  now = 222200; s.mark('engine'); s.mark('here'); s.seen({ bytes: 156e6, from: 0, to: 188800, kept: false });
  now = 244400; s.mark('site');
  const own = s.text({ n: 165, from: 222200, to: 388800 });
  expect(own).toBe('engine=222.2 net=156MB/188.8 kept=0MB unpack=22.2 programs=165@222.2-388.8 hidden=5.0');
  const line = `play=290.2 s file=120.2 site=113.1 modules=110.6(destruction 22.0 environment 21.7 territory 21.4) shaders=140.1 calm=10.5 join=10.8 ${own} page=403.8 s version=b12c1f9 on Chrome 159 / chromeos / webgl2`;
  expect(line.length).toBeLessThanOrEqual(300);
  expect(clean(line)).toBe(line);
});
