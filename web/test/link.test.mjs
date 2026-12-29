// The link in the worker, against a socket and a clock of the test: a page that stands still loses neither the link nor an event.
import { expect, test } from 'bun:test';
import { createLink, pageLink } from '../src/link.js';

/** A page, a worker and a server. `page.frozen` = its thread stands still: the messages for it wait. */
function stage() {
  const s = { now: 0, sockets: [], page: null, frozen: false, queue: [] };
  const fake = { onmessage: null, postMessage: (m) => s.worker.take(m) };
  const give = (data) => fake.onmessage({ data });
  s.worker = createLink({
    now: () => s.now,
    tell: (data) => (s.frozen ? s.queue.push(data) : give(data)),
    connect: (url) => {
      const socket = { url, readyState: 0, sent: [], send(x) { this.sent.push(x); }, close() { this.readyState = 3; this.onclose?.(); } };
      s.sockets.push(socket);
      return socket;
    },
  });
  s.page = pageLink(fake);
  s.accept = () => { const w = s.sockets.at(-1); w.readyState = 1; w.onopen(); return w; };
  s.wake = () => { s.frozen = false; for (const data of s.queue.splice(0)) give(data); };
  s.run = (seconds, each = () => {}) => { for (let i = 0; i < seconds * 10; i++) { s.now += 100; each(i); if (i % 10 === 9) s.worker.tick(); } };
  /** All frames that the page gets, as text or as the bytes. */
  s.read = () => {
    const out = [];
    for (let batch = s.page.take(); batch; batch = s.page.take()) {
      const view = new DataView(batch);
      for (let at = 0; at < batch.byteLength;) {
        const n = view.getUint32(at, true), bytes = new Uint8Array(batch, at + 5, n);
        out.push(view.getUint8(at + 4) ? new TextDecoder().decode(bytes) : [...bytes]);
        at += 5 + n;
      }
    }
    return out;
  };
  return s;
}
const binary = (...b) => ({ data: new Uint8Array(b).buffer });

test('frames go both ways in their order', () => {
  const s = stage();
  s.page.open('ws://x');
  expect(s.page.state()).toBe(0);
  const w = s.accept();
  expect(s.read()).toEqual([]);
  expect(s.page.state()).toBe(1);
  s.page.text('{"t":"join"}');
  s.page.data(btoa(String.fromCharCode(1, 255, 0)));
  expect(w.sent[0]).toBe('{"t":"join"}');
  expect([...new Uint8Array(w.sent[1])]).toEqual([1, 255, 0]);
  w.onmessage({ data: '{"t":"welcome","name":"Мир"}' });
  w.onmessage(binary(2, 9));
  w.onmessage({ data: '{"t":"inv"}' });
  expect(s.read()).toEqual(['{"t":"welcome","name":"Мир"}', [2, 9], '{"t":"inv"}']);
});

test('a page that stands still for 60 s: the pings go on, no event is lost, old poses are', () => {
  const s = stage();
  s.page.open('ws://x');
  const w = s.accept();
  s.read();
  s.frozen = true;
  let last = -1;
  s.run(60, (i) => {
    w.onmessage(binary(2, i & 255));
    if (i % 100 === 0) w.onmessage({ data: `{"t":"kill","n":${i}}` });
    last = i;
  });
  const pings = w.sent.filter((x) => typeof x === 'string' && x.includes('ping')).length;
  expect(pings).toBeGreaterThan(25);
  expect(w.readyState).toBe(1);
  s.wake();
  const got = s.read(), kills = got.filter((x) => typeof x === 'string'), poses = got.filter((x) => typeof x !== 'string');
  expect(kills.map((k) => JSON.parse(k).n)).toEqual([0, 100, 200, 300, 400, 500]);
  expect(poses.at(-1)).toEqual([2, last & 255]);
  expect(poses.length).toBeLessThan(35);
});

test('the round trip is the one of the link, not of the page', () => {
  const s = stage();
  s.page.open('ws://x');
  const w = s.accept();
  s.read();
  s.now += 5000;
  s.worker.tick();
  const asked = JSON.parse(w.sent.at(-1));
  s.now += 40;
  w.onmessage({ data: JSON.stringify({ t: 'pong', c: asked.c }) });
  w.onmessage(binary(2, 0));
  expect(s.read()).toEqual([[2, 0]]);
  expect(s.page.ping()).toBe(40);
});

test('the end of the link comes after its last frames', () => {
  const s = stage();
  s.page.open('ws://x');
  const w = s.accept();
  s.read();
  s.frozen = true;
  w.onmessage(binary(2, 1));
  w.onmessage({ data: '{"t":"full"}' });
  w.close();
  s.wake();
  expect(s.page.state()).toBe(1);
  expect(s.read()).toEqual([[2, 1], '{"t":"full"}']);
  expect(s.page.state()).toBe(3);
});

test('a new link gets nothing of the one before', () => {
  const s = stage();
  s.page.open('ws://x');
  const old = s.accept();
  s.read();
  s.frozen = true;
  old.onmessage({ data: 'old' });
  s.page.open('ws://y');
  old.onmessage?.({ data: 'old too' });
  s.wake();
  const w = s.accept();
  w.onmessage({ data: 'new' });
  expect(s.read()).toEqual(['new']);
  expect(old.readyState).toBe(3);
  s.page.close();
  expect(w.readyState).toBe(3);
  expect(s.page.state()).toBe(3);
});

test('a page that is gone for 3 minutes loses the link', () => {
  const s = stage();
  s.page.open('ws://x');
  const w = s.accept();
  s.read();
  s.run(400);      // a server that says nothing is no fault of the page
  expect(w.readyState).toBe(1);
  s.frozen = true;
  w.onmessage(binary(2, 1));
  s.run(185);
  expect(w.readyState).toBe(3);
});

test('the page knows why the link ended, until the next one', () => {
  const s = stage();
  s.page.open('ws://x');
  const w = s.accept();
  s.read();
  w.readyState = 3;
  w.onclose({ code: 1008, reason: 'too slow' });
  s.read();
  expect([s.page.state(), s.page.why()]).toEqual([3, '1008 too slow']);
  s.page.open('ws://x');
  s.accept();
  s.read();
  expect(s.page.why()).toBe('');
});
