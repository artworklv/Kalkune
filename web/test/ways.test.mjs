// The ways of the zombies on the real site against those of the old game (tools/old_ways.mjs).
import { expect, test } from 'bun:test';
import { existsSync } from 'node:fs';
import { createWays } from '../src/ways/index.js';
import old from './fixtures/ways.json';
import { siteWorld } from './siteWorld.mjs';

const DIR = new URL('../../models/', import.meta.url).pathname;
const base64 = (f) => Buffer.from(f.buffer, f.byteOffset, f.byteLength).toString('base64');
const matrix = ([x, y, z, w]) => [1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y)];

/** Walks from `p` as a zombie of the game: along the points of each answer. */
function walk(ways, player, p) {
  let [x, y, z] = p, first = null, lost = 0;
  const doors = [];
  for (let n = 0; n < 200; n++) {
    const a = new Float32Array(ways.ask({ op: 'ways', p: player, z: [7, x, y, z] }));
    if (!a[1]) return first === null ? null : { left: first, doors, end: [x, y, z], lost: ++lost };
    first ??= a[6];
    for (let i = 0; i < a[1]; i++) {
      const [px, py, pz, door, left] = a.subarray(2 + 5 * i, 7 + 5 * i);
      if (door >= 0 && doors.at(-1) !== door) doors.push(door);
      [x, y, z] = [px, py, pz];
      if (left < 0.3 || (i === a[1] - 1 && a[1] < 12)) return { left: first, doors, end: [x, y, z] };
    }
  }
  return { left: first, doors, end: [x, y, z], stuck: true };
}

test.skipIf(!existsSync(`${DIR}k16.glb`))('the ways on the site are those of the old game', async () => {
  const { bodies, doors, samples } = await siteWorld(DIR), ways = createWays();
  ways.ask({ op: 'world', add: bodies.map((f, i) => [i, base64(f)]), doors: doors.map((d) => [d.id, matrix(d.quat), d.at, d.box[0], d.box[1]]) });
  let found = 0;
  for (const [s, { player, from }] of samples.entries()) {
    ways.ask({ op: 'ways', p: player, z: [] });
    const began = performance.now();
    while (ways.work(1000));
    console.log(`player ${s}: ${ways.stats().places} places in ${Math.round(performance.now() - began)} ms`);
    from.forEach((p, i) => {
      const now = walk(ways, player, p), was = old[s][i];
      if (was?.left > 53 || (!was && now?.left > 45)) return;      // the old search ended at 55 m
      expect({ s, i, found: now !== null }).toEqual({ s, i, found: was !== null });
      if (!was) return;
      found++;
      expect(now.stuck ?? now.lost).toBeUndefined();
      // the push out of a wall depends on the order of the triangles: some places stand some cm elsewhere
      expect(Math.abs(now.left - was.left)).toBeLessThan(1.3);
      // the old zombie looked for the leaf only when he stood at it, so his list can miss one
      expect(now.doors).toEqual(expect.arrayContaining(was.doors));
      expect(Math.hypot(...now.end.map((v, c) => v - was.end[c]))).toBeLessThan(1.6);
    });
  }
  expect(found).toBeGreaterThan(40);
}, 60000);

test('a new wall closes the way, the hole in it opens it again', () => {
  const ways = createWays(), quad = (a, b, c, d) => [...a, ...b, ...c, ...a, ...c, ...d];
  const ground = new Float32Array(quad([-20, 0, -20], [20, 0, -20], [20, 0, 20], [-20, 0, 20]));
  const wall = (x0, x1) => quad([x0, 0, 3], [x1, 0, 3], [x1, 3, 3], [x0, 3, 3]);
  const ask = () => { ways.ask({ op: 'ways', p: [0, 0, 0], z: [] }); while (ways.work(1000)); return new Float32Array(ways.ask({ op: 'ways', p: [0, 0, 0], z: [1, 0.2, 0, 6] })); };
  ways.ask({ op: 'world', add: [['ground', base64(ground)]] });
  expect(ask()[1]).toBeGreaterThan(5);
  ways.ask({ op: 'world', add: [['wall', base64(new Float32Array(wall(-20, 20)))]] });
  expect(ask()[1]).toBe(0);
  ways.ask({ op: 'world', add: [['wall', base64(new Float32Array([...wall(-20, 6), ...wall(8, 20)]))]] });
  const way = ask();
  expect(way[1]).toBe(12);
  expect(way[6]).toBeGreaterThan(14);
  expect(way[2]).toBeGreaterThan(0.2);
});

test('the door on the way has its number, whatever its state', () => {
  const ways = createWays(), quad = (a, b, c, d) => [...a, ...b, ...c, ...a, ...c, ...d];
  const wall = (x0, x1) => quad([x0, 0, 3], [x1, 0, 3], [x1, 3, 3], [x0, 3, 3]);
  ways.ask({ op: 'world', add: [['all', base64(new Float32Array([...quad([-9, 0, -9], [9, 0, -9], [9, 0, 9], [-9, 0, 9]), ...wall(-9, 0), ...wall(1, 9)]))]],
    doors: [[42, [1, 0, 0, 0, 1, 0, 0, 0, 1], [0, 0, 3], [0, 0, -0.05], [1, 2, 0.05]]], turn: [[42, 1.5, 1.5, false]] });
  ways.ask({ op: 'ways', p: [0.5, 0, 0], z: [] });
  while (ways.work(1000));
  const a = new Float32Array(ways.ask({ op: 'ways', p: [0.5, 0, 0], z: [1, 0.5, 0, 5] })), seen = [];
  for (let i = 0; i < a[1]; i++) seen.push(a[5 + 5 * i]);
  expect(seen).toContain(42);
});

test('a door whose tile went away does not stand in the way of the one that comes with the tile again', () => {
  const ways = createWays(), leaf = (id) => [id, [1, 0, 0, 0, 1, 0, 0, 0, 1], [0, 0, 3], [0, 0, -0.05], [1, 2, 0.05]], a = { x: 0.5, y: 0, z: 2.5 }, b = { x: 0.5, y: 0, z: 3.5 };
  ways.ask({ op: 'world', doors: [leaf(1)] });
  ways.ask({ op: 'world', doors: [leaf(2)], turn: [[2, 1.5, 1.5, false]], away: [1] });
  expect(ways.doorBetween(a, b)).toMatchObject({ id: 2, target: 1.5 });
  expect(ways.stats().doors).toBe(1);
  ways.ask({ op: 'world', away: [2] });
  expect(ways.doorBetween(a, b)).toBe(null);
});

test('a strong door is worth a longer way, and a broken one is a way at once', () => {
  const ways = createWays(), quad = (a, b, c, d) => [...a, ...b, ...c, ...a, ...c, ...d];
  const wall = (x0, x1) => quad([x0, 0, 3], [x1, 0, 3], [x1, 3, 3], [x0, 3, 3]), leaf = (id, x) => [id, [1, 0, 0, 0, 1, 0, 0, 0, 1], [x, 0, 3], [0, 0, -0.05], [1, 2, 0.05]];
  // door 1 before the player, door 2 four metres beside it
  ways.ask({ op: 'world', add: [['all', base64(new Float32Array([...quad([-9, 0, -9], [9, 0, -9], [9, 0, 9], [-9, 0, 9]), ...wall(-9, 0), ...wall(1, 4), ...wall(5, 9)]))]], doors: [leaf(1, 0), leaf(2, 4)] });
  const through = (turn) => {
    ways.ask({ op: 'world', turn });
    ways.ask({ op: 'ways', p: [0.5, 0, 0], z: [] });
    while (ways.work(1000));
    const a = new Float32Array(ways.ask({ op: 'ways', p: [0.5, 0, 0], z: [1, 0.5, 0, 5] })), seen = [];
    for (let i = 0; i < a[1]; i++) if (a[5 + 5 * i] >= 0) seen.push(a[5 + 5 * i]);
    return seen[0] ?? 0;
  };
  expect(through([[1, 0, 0, false, 8], [2, 0, 0, false, 8]])).toBe(1);      // the near one
  expect(through([[1, 0, 0, false, 30], [2, 0, 0, false, 8]])).toBe(1);     // a new strength alone starts no search
  expect(through([[2, 0, 0, true, 8]])).toBe(2);                            // broken: the way goes round to it
  expect(through([[2, 0, 0, false, 8], [1, 0, 0, true, 8]])).toBe(1);       // restored, and the other one is gone
});

test.skipIf(!existsSync(`${DIR}k16.glb`))('a player on the fifth floor is no safer than one on the ground: the way goes to the street on both sides of the house', async () => {
  const { bodies, doors } = await siteWorld(DIR), ways = createWays(), flat = [33.6, 11.2, 6.9];
  ways.ask({ op: 'world', add: bodies.map((f, i) => [i, base64(f)]), doors: doors.map((d) => [d.id, matrix(d.quat), d.at, d.box[0], d.box[1]]) });
  ways.ask({ op: 'ways', p: flat, z: [] });
  while (ways.work(1000));
  for (const from of [[24, -0.96, -14], [50, -0.96, -12]]) expect(walk(ways, flat, from)).toMatchObject({ end: [expect.closeTo(33.6, 0), expect.closeTo(11.2, 0), expect.closeTo(6.9, 0)] });
}, 60000);

/** A meadow with sandbag walls: `rows` as the game sends them. The way of a zombie at (x, 0, z) to the player at 0. */
function meadow(rows) {
  const ways = createWays(), quad = (a, b, c, d) => [...a, ...b, ...c, ...a, ...c, ...d];
  ways.ask({ op: 'world', add: [[1, base64(new Float32Array(quad([-20, 0, -20], [20, 0, -20], [20, 0, 20], [-20, 0, 20])))]], walls: rows });
  const at = (x, z) => {
    ways.ask({ op: 'ways', p: [0, 0, 0], z: [] });
    while (ways.work(1000));
    const w = walk(ways, [0, 0, 0], [x, 0, z]), first = new Float32Array(ways.ask({ op: 'ways', p: [0, 0, 0], z: [7, x, 0, z] }));
    return { ...w, first };
  };
  return { ways, at };
}
/** Walks to the player and lists the walls on the way. */
function crossed(ways, x, z) {
  const out = [];
  for (let n = 0, y = 0; n < 60; n++) {
    const a = new Float32Array(ways.ask({ op: 'ways', p: [0, 0, 0], z: [7, x, y, z] }));
    if (!a[1]) break;
    for (let i = 0; i < Math.min(a[1], 4); i++) {
      if (a[5 + 5 * i] <= -2) out.push(-2 - a[5 + 5 * i]);
      [x, y, z] = a.subarray(2 + 5 * i, 5 + 5 * i);
    }
    if (a[1] < 4) break;
  }
  return { walls: [...new Set(out)], end: Math.hypot(x, z) };
}
const ring = (cost) => Array.from({ length: 8 }, (_, i) => {
  const a = i * Math.PI / 4, m = [Math.sin(a) * 2.414, Math.cos(a) * 2.414], e = [Math.cos(a), -Math.sin(a)];
  return [i + 1, cost[i], 0, 1.1, m[0] - e[0], m[1] - e[1], m[0] + e[0], m[1] + e[1]];
});

test('the way goes round a wall of 4 m, and over one that is long', () => {
  const short = meadow([[1, 6, 0, 1.1, -2, 3, 0, 3], [2, 6, 0, 1.1, 0, 3, 2, 3]]);
  short.at(0, 6);
  expect(crossed(short.ways, 1.2, 6)).toEqual({ walls: [], end: expect.closeTo(0, 0) });
  const long = meadow([[1, 6, 0, 1.1, -12, 3, 0, 3], [2, 6, 0, 1.1, 0, 3, 12, 3]]);
  long.at(0, 6);
  expect(crossed(long.ways, 1.2, 6)).toEqual({ walls: [2], end: expect.closeTo(0, 0) });
});

test('the way into a closed ring goes through the weak piece near by, and a gap opens it', () => {
  const { ways, at } = meadow(ring([6, 6, 1.5, 6, 6, 6, 6, 6]));
  at(0, 8);
  expect(crossed(ways, 0, 8)).toEqual({ walls: [3], end: expect.closeTo(0, 0) });
  ways.ask({ op: 'world', walls: ring([6, 1, 6, 6, 6, 6, 6, 6]) });      // another one is worn now, the same places
  const places = ways.stats().places;
  at(0, 8);
  expect(crossed(ways, 0, 8).walls).toEqual([2]);
  expect(ways.stats().places).toBe(places);
  ways.ask({ op: 'world', fell: [1] });
  at(0, 8);
  expect(crossed(ways, 0, 8)).toEqual({ walls: [], end: expect.closeTo(0, 0) });
});
