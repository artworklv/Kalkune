import { expect, test } from 'bun:test';
import { createCardTime } from '../src/cardTime.js';

// a card that answers when the test says so
function card(has = true, renderer = 'ANGLE (NVIDIA, OpenGL 4.5.0)') {
  const c = { QUERY_RESULT_AVAILABLE: 1, QUERY_RESULT: 2, jumped: false, asked: [] };
  let open = null;
  const time = createCardTime({
    getExtension: () => (has ? {} : null), createQuery: () => ({}),
    beginQuery(kind, q) { expect(open).toBe(null); q.ms = undefined; open = q; c.asked.push(q); }, endQuery() { open = null; },
    getQueryParameter(q, what) { if (what === 1) return q.ms !== undefined; expect(q.ms).toBeDefined(); return q.ms * 1e6; },
    getParameter() { const was = c.jumped; c.jumped = false; return was; },
  }, () => renderer);
  return { c, time, frame(ms) { time.begin(c); time.end(c); if (ms !== undefined) for (const q of c.asked) q.ms ??= ms; } };
}

test('the time of the card is smooth, and only a new answer counts', () => {
  const { time, frame } = card();
  frame(10);
  expect(time.ms()).toBe(0);                      // no answer in the frame of the question
  frame(10); frame(20);
  expect(time.ms()).toBe(10);
  expect(time.ms()).toBe(0);
  frame();
  expect(time.ms()).toBeCloseTo(12);
});

test('nobody waits for a card that does not answer, and it gets 4 questions at most', () => {
  const { c, time, frame } = card();
  for (let i = 0; i < 9; i++) frame();
  expect(c.asked.length).toBe(4);
  expect(time.ms()).toBe(0);
});

test('an answer from before a jump of the clock does not count', () => {
  const { c, time, frame } = card();
  frame(10); frame(900);
  time.ms();
  c.jumped = true;
  frame(10);
  expect(time.ms()).toBe(0);
  frame();
  expect(time.ms()).toBe(10);
});

test('a browser without the extension says so, and Metal counts as one', () => {
  for (const { c, time, frame } of [card(false), card(true, 'ANGLE (Apple, ANGLE Metal Renderer: Apple M1 Pro)')]) {
    frame(); frame();
    expect(c.asked.length).toBe(0);
    expect(time.ms()).toBe(-1);
  }
});

test('the work of the page is counted from the start of its frame', () => {
  const { c, time } = card(false);
  for (let i = 0; i < 30; i++) { time.start(); time.begin(c); for (const e = performance.now() + 4; performance.now() < e;); time.end(c); }
  expect(time.page()).toBeGreaterThan(3.9);
  expect(time.page()).toBeLessThan(8);
});
