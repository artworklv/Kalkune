#!/usr/bin/env bun
// The suites of one part of the check: tools/suites.mjs <part>/<parts>. Each suite is in exactly one part, the long ones first, so that
// all parts need about the same time. A suite without a time here is a short one.
import { readdirSync } from 'node:fs';
const SECONDS = { zombies: 125, vehicles: 104, dead_at_walls: 82, sound: 75, destruction: 68, movement: 49, site: 49, weapons: 46, fences: 39, loose: 31,
  territory: 30, works: 25, aim_marks: 25, binoculars: 32, folk_lines: 25, interface: 31, turrets: 20, way: 19, app_start: 30, plants: 18, doors: 17, net: 16, probe: 11, squads: 10, players: 10, garages: 9 };
export function parts(names, n) {
  const all = Array.from({ length: n }, () => ({ s: 0, names: [] })), time = (x) => SECONDS[x] ?? 4;
  for (const x of [...names].sort((a, b) => time(b) - time(a) || (a < b ? -1 : 1))) {
    const least = all.reduce((a, b) => (b.s < a.s ? b : a));
    least.names.push(x);
    least.s += time(x);
  }
  return all.map((p) => p.names);
}
export const suites = () => readdirSync(`${import.meta.dir}/../game/tests`).flatMap((f) => f.match(/^test_(\w+)\.gd$/)?.[1] ?? []);
if (import.meta.main) {
  const [part, n] = (process.argv[2] ?? '1/1').split('/').map(Number);
  if (!(part >= 1 && part <= n)) throw new Error('use: tools/suites.mjs <part>/<parts>');
  console.log(parts(suites(), n)[part - 1].join('\n'));
}
