import { expect, test } from 'bun:test';
import { newName } from '../src/glNames.js';

test('the fences of many frames need few names and leave the other tables alone', () => {
  const GL = { counter: 1 }, syncs = [], buffers = [], live = [];
  for (let k = 0; k < 500; k++) buffers[newName(GL, buffers)] = { k };
  for (let frame = 0; frame < 100000; frame++) {
    const id = newName(GL, syncs);
    expect(syncs[id]).toBe(null);
    syncs[id] = { frame };
    live.push(id);
    if (live.length > 3) syncs[live.shift()] = null;
  }
  expect(syncs.length).toBeLessThan(12);
  expect(buffers.length).toBe(501);
  expect(GL.counter).toBe(501);
});

test('no name of a living object is given again', () => {
  const GL = { counter: 1 }, table = [], live = new Map();
  let seed = 7;
  const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (let k = 0; k < 20000; k++) {
    if (live.size && random() < 0.48) { const id = [...live.keys()][Math.floor(random() * Math.min(20, live.size))]; live.delete(id); table[id] = null; continue; }
    const id = newName(GL, table);
    expect(id > 0 && id < GL.counter && !live.has(id)).toBe(true);
    live.set(id, table[id] = { k });
  }
  expect(table.length).toBeLessThan(3 * live.size + 200);
});
