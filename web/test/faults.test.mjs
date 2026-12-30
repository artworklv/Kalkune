// The reports of the page: few messages, none lost by an error loop, nothing private.
import { expect, test } from 'bun:test';
import { browser, clean, createFaults, listen } from '../src/faults.js';
import cases from './faults.cases.json';

function stage() {
  const s = { now: 0, sent: [], up: true, timers: [] };
  s.faults = createFaults({
    now: () => s.now,
    later: (f, ms) => s.timers.push({ at: s.now + ms, f }),
    send: (text) => { if (s.up) s.sent.push({ at: s.now, ...JSON.parse(text) }); return s.up; },
  });
  s.run = (ms, each = () => {}) => {
    for (const end = s.now + ms; s.now < end; s.now += 100) {
      each();
      for (const timer of s.timers.filter((t) => t.at <= s.now)) { s.timers.splice(s.timers.indexOf(timer), 1); timer.f(); }
    }
  };
  return s;
}

test('nothing goes out before the server says that it knows the message', () => {
  const s = stage();
  s.faults.note('error', 'a');
  s.run(60000);
  expect(s.sent).toEqual([]);
  expect(s.timers).toEqual([]);
  s.faults.open(true);
  s.run(1000);
  expect(s.sent).toEqual([{ at: 60000, t: 'clog', k: 'error', m: 'a', n: 1 }]);
});

test('one message in 5 s, the errors before the speed, equal texts with their number', () => {
  const s = stage();
  s.faults.open(true);
  s.faults.note('perf', 'fps=60');
  s.run(100);
  s.faults.note('perf', 'fps=50');
  s.faults.note('perf', 'fps=40');
  s.faults.note('error', 'no zombie 12');
  s.faults.note('error', 'no zombie 13', 4);
  s.run(20000);
  expect(s.sent.map(({ at, k, m, n }) => [at, k, m, n])).toEqual([[0, 'perf', 'fps=60', 1], [5000, 'error', 'no zombie 12', 5], [10000, 'perf', 'fps=40', 1]]);
});

test('an error of each frame does not take the place of another one', () => {
  const s = stage();
  s.faults.open(true);
  let i = 0;
  s.run(3600000, () => { s.faults.note('error', 'loop'); if (++i % 600 === 0) s.faults.note('perf', `fps=${i}`); });
  expect(s.sent.filter((m) => m.m === 'loop').length).toBeLessThan(9);
  expect(s.sent.length).toBeLessThanOrEqual(40);
  const before = s.sent.length;
  s.faults.note('error', 'another');
  s.run(6000);
  expect(s.sent.length).toBe(before + 1);
  expect(s.sent.at(-1).m).toBe('another');
});

test('never more than 40 in a visit', () => {
  const s = stage();
  s.faults.open(true);
  let i = 0;
  s.run(1200000, () => s.faults.note('error', `fault ${String.fromCharCode(97 + (i % 26), 97 + (i++ / 26 | 0) % 26)}`));
  expect(s.sent.length).toBe(40);
  for (let k = 1; k < 40; k++) expect(s.sent[k].at - s.sent[k - 1].at).toBeGreaterThanOrEqual(5000);
});

test('a report waits for the next link', () => {
  const s = stage();
  s.faults.open(true);
  s.up = false;
  s.faults.note('warn', 'the link ended: 1006');
  s.run(30000);
  s.up = true;
  s.faults.open(true);
  s.run(1000);
  expect(s.sent.map((m) => m.m)).toEqual(['the link ended: 1006']);
});

test('no address, no query and no secret goes out', () => {
  expect(clean('no wss://k16.example.org/ws?token=abc here')).toBe('no /ws here');
  expect(clean('models/a.glb?name=Edgar&x=1: 503\n  again')).toBe('models/a.glb: 503 again');
  expect(clean(`10.1.2.3 ${'ab12'.repeat(10)}`)).toBe('· ·');
  expect(clean('ab '.repeat(200)).length).toBe(300);
});

test('the browser in three words', () => {
  const agent = 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36';
  expect(browser(agent)).toBe('Chrome 143 / mac / webgl2');
  expect(browser(`${agent} Edg/143.0.0.0`)).toBe('Edge 143 / mac / webgl2');
  expect(browser('Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0')).toBe('Firefox 140 / linux / webgl2');
  expect(browser('Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15')).toBe('Safari 18 / mac / webgl2');
  expect(browser('x')).toBe('other ? / other / webgl2');
});

test('the errors of the scripts, of files and of promises', () => {
  const page = new EventTarget(), heard = [];
  listen(page, (...what) => heard.push(what));
  const say = (type, more) => page.dispatchEvent(Object.assign(new Event(type), more));
  say('error', { error: Object.assign(new RangeError('too deep'), { stack: 'RangeError: too deep\n at f (https://a.b/loader.js?x=1:3:44)' }) });
  say('error', { message: 'Script error.' });
  say('unhandledrejection', { reason: Object.assign(new Error('gone'), { stack: '' }) });
  say('unhandledrejection', { reason: Object.assign(new Error('x'), { name: 'AbortError' }) });
  expect(heard).toEqual([['error', 'js: RangeError: too deep (loader.js:3:44)'], ['error', 'js: Error: gone']]);
});

// The app has the same rules in GDScript (game/net/faults.gd). Both must pass these cases; game/tests/test_faults.gd is the other half.
// FAULTS_WRITE=1 bun test test/faults.test.mjs writes the answers of the page into the file again, after a rule changed here.
const letters = (j) => String.fromCharCode(97 + (j % 26), 97 + ((j / 26) | 0) % 26);
function play({ steps, until }) {
  const s = stage();
  s.run(until, () => {
    for (const step of steps) {
      const j = 'at' in step ? (step.at === s.now ? 0 : -1) : s.now >= step.from && s.now < step.to && (s.now - step.from) % step.each === 0 ? (s.now - step.from) / step.each : -1;
      if (j < 0) continue;
      if (step.do === 'open') s.faults.open(step.yes);
      else if (step.do === 'link') s.up = step.up;
      else s.faults.note(step.k, step.m.replace('{i}', j + 1).replace('{w}', letters(j)), step.n ?? 1);
    }
  });
  return s.sent.map(({ at, k, m, n }) => [at, k, m, n]);
}

test('the cases that the app must pass too', async () => {
  if (process.env.FAULTS_WRITE) {
    const again = { ...cases, clean: cases.clean.map(([text]) => [text, clean(text)]), plays: cases.plays.map((p) => ({ ...p, sent: play(p) })) };
    await Bun.write(new URL('./faults.cases.json', import.meta.url), `${JSON.stringify(again, null, 1)}\n`);
  }
  expect(cases.clean.length).toBeGreaterThanOrEqual(19);
  for (const [text, cleaned] of cases.clean) expect(clean(text)).toBe(cleaned);
  expect(cases.plays.length).toBeGreaterThanOrEqual(6);
  for (const p of cases.plays) expect([p.title, play(p)]).toEqual([p.title, p.sent]);
});
