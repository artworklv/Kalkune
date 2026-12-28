import { expect, test } from 'bun:test';
import { createCells } from '../src/occlusion.js';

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
