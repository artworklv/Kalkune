import { expect, test } from 'bun:test';
import { createCells, createOcclusion, ringOf } from '../src/occlusion.js';

// a camera at `eye` that looks along −z, turned by `yaw`
const view = (cells, eye, yaw = 0) => cells.step(eye, [Math.cos(yaw), 0, -Math.sin(yaw), 0, 1, 0, Math.sin(yaw), 0, Math.cos(yaw)], 0.8, 0.5, 0.05);
/** Some frames in which the card sees no sample of any box. */
function hide(cells, eye, yaw, n = 12) { for (let i = 0; i < n; i++) for (const [o] of view(cells, eye, yaw).ask) { cells.asked(o); cells.answer(o, false); } }
const hidden = (cells, id) => cells.cells.get(id).hidden;

test('a box that was only partly in the view shows at once when a turn brings the rest of it', () => {
  const cells = createCells();
  cells.set(0, -1, -30, -2, -21, 30, 2, -20);      // wider than the view
  cells.set(1, -1, -2, -2, -21, 2, 2, -20);        // all of it is in the view
  hide(cells, [0, 0, 0], 0);
  expect([hidden(cells, 0), hidden(cells, 1)]).toEqual([true, true]);
  view(cells, [0, 0, 0], 0.15);
  expect([hidden(cells, 0), hidden(cells, 1)]).toEqual([false, true]);
});

test('a box in a hidden box is hidden without a question; a jump, the camera beside it and a seen sample show it', () => {
  const cells = createCells();
  cells.set(0, -1, -2, -2, -24, 2, 2, -20);
  cells.set(1, 0, -1, -1, -23, 1, 1, -21);
  hide(cells, [0, 0, 0], 0);
  expect(hidden(cells, 1)).toBe(true);
  for (let i = 0; i < 4; i++) expect(view(cells, [0, 0, 0]).ask.map(([o]) => o.id)).not.toContain(1);
  view(cells, [5, 0, 0]);
  expect([hidden(cells, 0), hidden(cells, 1)]).toEqual([false, false]);
  hide(cells, [5, 0, 0], 0);
  expect(hidden(cells, 0)).toBe(true);
  let asked = [];
  while (!asked.length) asked = view(cells, [5, 0, 0]).ask;
  cells.asked(asked[0][0]);
  cells.answer(asked[0][0], true);
  view(cells, [5, 0, 0]);
  expect(hidden(cells, 0)).toBe(false);
});

test('an answer for the old place of a box that moved does not count', () => {
  const cells = createCells();
  cells.set(0, -1, -1, -1, -21, 1, 1, -20);
  hide(cells, [0, 0, 0], 0);
  cells.set(0, -1, 3, -1, -21, 5, 1, -20);
  view(cells, [0, 0, 0]);
  expect(hidden(cells, 0)).toBe(false);
});

/** A graphics card whose answers come `late` frames after the question, and take `ms` for each call. `sees(i)` = a sample of the box of the i-th question of the frame is there. */
function card(ms, late = 2) {
  let frame = 0, asked = 0;
  const calls = { getQueryParameter: 0, fenceSync: 0 }, c = { QUERY_RESULT: 1, QUERY_RESULT_AVAILABLE: 2, SYNC_STATUS: 3, SIGNALED: 4 }, seen = { yes: false };
  const gl = new Proxy({
    getQueryParameter(q, what) { calls.getQueryParameter++; for (const end = performance.now() + ms; performance.now() < end;); return what === c.QUERY_RESULT ? q.sample : frame - q.at >= late; },
    createQuery: () => ({}),
    beginQuery(_, q) { q.at = frame; q.sample = seen.yes; asked++; },
    fenceSync() { calls.fenceSync++; return { at: frame }; },
    getSyncParameter: (f) => (frame - f.at >= late ? c.SIGNALED : 0),
  }, { get: (o, k) => o[k] ?? (() => ({})) });
  const boxes = createOcclusion(gl);
  const picture = (x = 0, hold = false) => {
    frame++;
    const changes = boxes.frame(x, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0.8, 0.5, 0.05, 900, 100, 50, hold);
    if (boxes.due(100, 50)) boxes.draw(c, { colors: [], array: null });
    return changes;
  };
  return { boxes, calls, picture, seen, asked: () => asked, c };
}
const HOUSES = 12, street = (boxes) => { for (let i = 0; i < HOUSES; i++) boxes.cells.set(i, -1, -6 + i, -1, -21, -5.2 + i, 1, -20); };

test('quick answers: no fence, and the questions stay as they are', () => {
  const { boxes, calls, picture } = card(0);
  street(boxes);
  for (let i = 0; i < 200; i++) picture();
  expect(calls.fenceSync).toBe(0);
  expect([...boxes.cells.cells.values()].every((o) => o.hidden)).toBe(true);
});

test('dear answers: one call for each, behind a fence, and what comes into view shows some frames later', () => {
  const { boxes, calls, picture, seen, asked } = card(0.3);
  street(boxes);
  for (let i = 0; i < 90; i++) picture();
  const before = [asked(), calls.getQueryParameter];
  for (let i = 0; i < 60; i++) picture();
  expect(calls.fenceSync).toBeGreaterThan(20);
  expect(calls.getQueryParameter - before[1]).toBeLessThanOrEqual(asked() - before[0] + 2 * HOUSES);
  expect([...boxes.cells.cells.values()].every((o) => o.hidden)).toBe(true);
  seen.yes = true;                               // the wall in front is gone
  let frames = 0;
  while ([...boxes.cells.cells.values()].some((o) => o.hidden)) { picture(); if (++frames > 20) break; }
  expect(frames).toBeLessThanOrEqual(5);
  seen.yes = false;
  for (let i = 0; i < 40; i++) picture();
  expect(picture(0, true).split(' ').length).toBe(HOUSES);      // a door opens: all show in this frame
});

test('dear answers: a moving camera asks with larger boxes', () => {
  const size = (cells, x) => { const [, lo, hi] = cells.step([x, 0, 0], [1, 0, 0, 0, 1, 0, 0, 0, 1], 0.8, 0.5, 0.05).ask[0] ?? []; return lo && hi[0] - lo[0]; };
  const sizes = [false, true].map((dear) => {
    const cells = createCells();
    cells.set(0, -1, -1, -1, -21, 1, 1, -20);
    if (dear) cells.spare();
    let out;
    for (let i = 0; i < 20; i++) out = size(cells, i * 0.1) ?? out;
    return out;
  });
  expect(sizes[1] - sizes[0]).toBeCloseTo(1, 1);      // 5 frames of 0.1 m on both sides
});

test('a far box is a little larger than its things for a camera that stands, and as large as before for one that runs', () => {
  const margin = (way) => {
    const cells = createCells();
    let out;
    cells.set(0, -1, -5, -5, -305, 5, 5, -300);
    for (let i = 0; i < 12; i++) out = cells.step([i * way, 0, 0], [1, 0, 0, 0, 1, 0, 0, 0, 1], 0.8, 0.5, 0.05).ask[0] ?? out;
    return -5 - out[1][0];
  };
  expect(margin(0)).toBeCloseTo(1.2, 1);
  expect(margin(0.085)).toBeCloseTo(6, 1);       // 5 m in a second at 60 pictures in a second
  expect(margin(0.5)).toBeCloseTo(6, 1);
});

test('the mask of a sight covers no point of a round field, and all but a thin edge of the rest', () => {
  for (const [r, side, aspect] of [[0.47, 0, 1.35], [0.47, 0, 1.78], [0.35, 0, 0.7], [0.51, 0, 1], [0.37, 0.288, 1.35], [0.464, 0.359, 1.78]]) {
    const t = ringOf(r, side, aspect), covered = new Uint8Array(200 * 200);
    for (let i = 0; i < t.length; i += 18) {      // two triangles = one rectangle
      const [x0, y0, x1, y1] = [t[i], t[i + 1], t[i + 6], t[i + 7]];
      for (let y = 0; y < 200; y++) for (let x = 0; x < 200; x++) { const u = (x + 0.5) / 100 - 1, v = (y + 0.5) / 100 - 1; if (u > x0 && u < x1 && v > y0 && v < y1) covered[200 * y + x] = 1; }
    }
    let black = 0, area = 0;
    for (let i = 0; i < t.length; i += 18) area += (t[i + 6] - t[i]) * (t[i + 7] - t[i + 1]) / 4;
    for (let y = 0; y < 200; y++) for (let x = 0; x < 200; x++) {
      const u = ((x + 0.5) / 100 - 1) * aspect / 2, v = ((y + 0.5) / 100 - 1) / 2, free = Math.hypot(Math.abs(u) - side, v) < r;
      if (free) expect(covered[200 * y + x]).toBe(0); else black++;
    }
    expect(area).toBeGreaterThan(0.15);
    expect(Math.abs(black / 40000 - area)).toBeLessThan(0.006);
  }
});

test('a mask is drawn once in a frame, in the picture of the game only, and the boxes know nothing of it', () => {
  const { boxes, c, picture } = card(0), state = { colors: [], array: null };
  street(boxes);
  for (let i = 0; i < 40; i++) picture();
  expect(boxes.rings(100, 50)).toBe(false);
  boxes.mask(0.47, 0);
  picture();
  expect([boxes.rings(512, 512), boxes.rings(100, 50)]).toEqual([false, true]);
  boxes.cover(c, state);
  expect(boxes.rings(100, 50)).toBe(false);
  for (let i = 0; i < 40; i++) picture();
  expect([...boxes.cells.cells.values()].every((o) => o.hidden)).toBe(true);
  boxes.mask(0, 0);
  picture();
  expect(boxes.rings(100, 50)).toBe(false);
});
