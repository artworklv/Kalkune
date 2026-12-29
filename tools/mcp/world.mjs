// The land for an agent and for the bot: names, heights, ways. All of it comes from data files (world.json, data/sectors.json), nothing from a server.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { Problem } from './api.mjs';

export const ROOT = join(import.meta.dir, '../..');
export const WORLD = JSON.parse(readFileSync(join(import.meta.dir, 'world.json'), 'utf8'));
export const { sectors: SECTORS } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8'));
export const sectorOf = (id) => {
  const s = SECTORS.find((x) => x.id === id);
  if (!s) throw new Problem(`There is no sector "${id}". The ids are: ${SECTORS.map((x) => x.id).join(', ')}.`);
  return s;
};
export const flat = (a, b) => Math.hypot(a[0] - b[0], a[2] - b[2]);
export const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
const round = (v) => Math.round(v * 10) / 10;

// ---- heights

const CELL = 40, cells = new Map();
const cellOf = (x, z) => `${Math.floor(x / CELL)},${Math.floor(z / CELL)}`;
const known = (x, y, z) => { const k = cellOf(x, z); if (!cells.has(k)) cells.set(k, []); cells.get(k).push([x, y, z]); };
for (let i = 0; i < WORLD.ground.length; i += 3) known(WORLD.ground[i] / 10, WORLD.ground[i + 2] / 100, WORLD.ground[i + 1] / 10);
for (const [, , pts] of WORLD.roads) for (const [x, z, y] of pts) known(x / 10, y / 100, z / 10);
for (const [x, z, , y] of WORLD.houses) known(x, y, z);
for (const s of SECTORS) { known(...s.sp.p); for (const b of s.breach) for (const q of b.spots) known(...q.slice(0, 3)); }

/** The height of the ground from the nearest known places. Good to about 0.5 m on a road and at a strongpoint, worse between them. */
export function height(x, z) {
  for (let r = 1; r <= 8; r *= 2) {
    const near = [];
    for (let i = -r; i <= r; i++) for (let j = -r; j <= r; j++) for (const q of cells.get(cellOf(x + i * CELL, z + j * CELL)) ?? []) near.push([Math.hypot(q[0] - x, q[2] - z), q[1]]);
    if (near.length < 3) continue;
    near.sort((a, b) => a[0] - b[0]);
    let sum = 0, all = 0;
    for (const [d, y] of near.slice(0, 5)) { const w = 1 / (d * d + 0.01); sum += w * y; all += w; }
    return sum / all;
  }
  return 0;
}

// ---- ways

const nodes = [], links = [];
function line(points) {
  let was = -1;
  for (const p of points) {
    const i = nodes.push(p) - 1;
    links.push([]);
    if (was >= 0) { const d = flat(nodes[was], p); links[was].push([i, d]); links[i].push([was, d]); }
    was = i;
  }
}
const ROAD = (() => {
  for (const [, , pts] of WORLD.roads) line(pts.map(([x, z, y]) => [x / 10, y / 100, z / 10]));
  const roads = nodes.length;
  for (const ways of Object.values(WORLD.foot)) for (const way of ways) line(way.map(([x, z]) => [x, height(x, z), z]));
  // two ways that meet have no common point
  for (let i = 0; i < nodes.length; i++) for (let j = i + 1; j < nodes.length; j++) {
    const d = flat(nodes[i], nodes[j]);
    if (d < 12 && !links[i].some(([k]) => k === j)) { links[i].push([j, d]); links[j].push([i, d]); }
  }
  return roads;
})();

/** The houses that the straight line from `a` to `b` goes through (each house is a circle, a bit smaller than its corners). */
export function housesOn(a, b) {
  const dx = b[0] - a[0], dz = b[2] - a[2], l = dx * dx + dz * dz || 1;
  return WORLD.houses.filter(([x, z, r]) => {
    const t = Math.min(Math.max(((x - a[0]) * dx + (z - a[2]) * dz) / l, 0), 1);
    return Math.hypot(a[0] + t * dx - x, a[2] + t * dz - z) < 0.6 * r;
  }).length;
}

/**
 * The way from `a` to `b`: straight when it is short and free, else over the roads (and, on foot, the checked foot ways of the sectors).
 * `{way: [points after a], m, houses}`; `houses` = how many houses the parts away from the roads cross.
 */
export function route(a, b, { vehicle = false } = {}) {
  const straight = { way: [b], m: flat(a, b), houses: housesOn(a, b) };
  if (straight.m < 25 || (straight.m < 120 && !straight.houses)) return straight;
  const n = vehicle ? ROAD : nodes.length, best = new Float64Array(n).fill(Infinity), from = new Int32Array(n).fill(-1), done = new Uint8Array(n);
  // the way across the fields to a road costs more than the road
  const FIELD = 2;
  for (let i = 0; i < n; i++) best[i] = FIELD * flat(a, nodes[i]);
  let end = -1, total = FIELD * straight.m + 200 * straight.houses;
  for (;;) {
    let i = -1;
    for (let k = 0; k < n; k++) if (!done[k] && (i < 0 || best[k] < best[i])) i = k;
    if (i < 0 || best[i] >= total) break;
    done[i] = 1;
    const last = best[i] + FIELD * flat(nodes[i], b);
    if (last < total) { total = last; end = i; }
    for (const [j, d] of links[i]) if (j < n && best[i] + d < best[j]) { best[j] = best[i] + d; from[j] = i; }
  }
  if (end < 0) return straight;
  const way = [b];
  for (let i = end; i >= 0; i = from[i]) way.unshift(nodes[i]);
  let m = 0, was = a;
  for (const p of way) { m += flat(was, p); was = p; }
  return { way, m, houses: housesOn(a, way[0]) + housesOn(way.at(-2) ?? a, b) };
}

// ---- names

const PLACES = [
  ...SECTORS.flatMap((s) => [
    { name: s.name[0], id: s.id, kind: 'sector', p: s.sp.p },
    ...s.breach.map((b, i) => ({ name: `breach place ${i} of ${s.id}`, id: `${s.id}/${i}`, kind: 'breach', p: b.p })),
  ]),
  ...WORLD.places.map(([name, kind, x, y, z]) => ({ name, kind, p: [x, y ?? height(x, z), z] })),
];
const plain = (text) => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();

/** The places whose name, id or kind has all words of `text`, the best first. */
export function places(text, kind = null) {
  const words = plain(text).split(/\s+/).filter(Boolean);
  return PLACES.filter((p) => !kind || p.kind === kind).map((p) => {
    const all = plain(`${p.id ?? ''} ${p.name} ${p.kind}`), exact = p.id === text ? 100 : 0;
    return [exact + (words.every((w) => all.includes(w)) ? 10 + (p.kind === 'sector' ? 5 : 0) - all.length / 100 : 0), p];
  }).filter(([v]) => v > 0).sort((a, b) => b[0] - a[0]).map(([, p]) => p);
}

/** A place from an agent: `[x, z]`, `[x, y, z]`, "x,z", the id of a sector, `sector/0` for a breach place, or a name. */
export function place(at) {
  const numbers = Array.isArray(at) ? at : /^\s*-?[\d.]+(\s*,\s*-?[\d.]+){1,2}\s*$/.test(at) ? at.split(',').map(Number) : null;
  if (numbers) {
    if (!numbers.every(Number.isFinite) || numbers.length < 2) throw new Problem(`"${at}" is no place: give x,z or x,y,z in metres.`);
    const [x, z] = numbers.length === 2 ? numbers : [numbers[0], numbers[2]];
    return [x, numbers.length === 3 ? numbers[1] : height(x, z), z];
  }
  const [found] = places(at);
  if (!found) throw new Problem(`No place has the name "${at}". Use map_find with another word, a sector id (${SECTORS.slice(0, 5).map((s) => s.id).join(', ')}, …) or "x,z" in metres.`);
  return [...found.p];
}

const WINDS = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
/** The bearing of +x is 162.4 degrees (`NORTH` in game/map/world_map.gd), and +z is 90 degrees clockwise from it. */
export const compass = (a, b) => WINDS[Math.round((Math.atan2(b[2] - a[2], b[0] - a[0]) * 180 / Math.PI + 162.4 + 360) / 45) % 8];
export const metres = (p) => p.map(round);
