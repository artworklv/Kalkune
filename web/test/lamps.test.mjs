import { expect, test } from 'bun:test';
import { existsSync } from 'node:fs';
import { lampPlan, rules, zoneBoxes, zoneTable } from '../src/lamps.js';

const models = new URL('../../models/', import.meta.url), here = existsSync(new URL('k16_meta.json', models));
const json = (name) => Bun.file(new URL(name, models)).json();

test.skipIf(!here)('the shader rules of the lamps are the rules of the plan (tools/lamp_rules.mjs)', async () => {
  const plan = lampPlan(await json('k16_meta.json'), await json('kvartal.json'));
  expect(await Bun.file(new URL('../../game/world/lamp_rules.gdshaderinc', import.meta.url)).text()).toBe(rules(plan));
});

test.skipIf(!here)('a point in a zone of the quarter is in the box of its building, so the shader still finds the same zone', async () => {
  const { list } = lampPlan(await json('k16_meta.json'), await json('kvartal.json')).zones, boxes = zoneBoxes(list), T = zoneTable(list);
  const zoneOf = (x, y, z, nx, nz, from = 0, to = list.length) => {
    for (let i = from; i < to; i++) {
      const Z = list[i], dx = x + nx * Z.out - Z.ox, dz = z + nz * Z.out - Z.oz, u = dx * Z.c + dz * Z.s, v = dz * Z.c - dx * Z.s;
      if (u >= 0 && v >= 0 && u < Z.w && v < Z.l && y <= Z.top) return i;
    }
    return -1;
  };
  let seed = 7, found = 0;
  const random = (a, b) => { seed = (seed * 16807) % 2147483647; return a + (b - a) * seed / 2147483647; };
  for (let i = 0; i < 40000; i++) {
    const Z = list[i % list.length], u = random(-1, Z.w + 1), v = random(-1, Z.l + 1), turn = random(0, 7), y = random(Z.top - 6, Z.top + 1);
    // each second one at the very edge, with a normal that points into the zone
    const at = i % 2 ? [u, v] : [i % 4 ? -Z.out : Z.w + Z.out, v], x = Z.ox + at[0] * Z.c - at[1] * Z.s, z = Z.oz + at[0] * Z.s + at[1] * Z.c;
    const n = i % 2 ? [Math.cos(turn), Math.sin(turn)] : [i % 4 ? Z.c : -Z.c, i % 4 ? Z.s : -Z.s], all = zoneOf(x, y, z, ...n);
    const hit = boxes.filter((b) => x > b.x0 && x < b.x1 && z > b.z0 && z < b.z1 && y < b.top), from = Math.min(list.length, ...hit.map((b) => b.from)), to = Math.max(0, ...hit.map((b) => b.to));
    found += +(all >= 0);
    if (zoneOf(x, y, z, ...n, from, to) !== all) throw new Error(`the point ${[x, y, z]} is in zone ${all}, and the boxes say ${from} to ${to}`);
    const [sx, sz] = [Math.floor((x - T.x0) / 10), Math.floor((z - T.z0) / 10)], out = sx < 0 || sz < 0 || sx >= T.nx || sz >= T.nz, [a, b] = out ? [0, 0] : T.rows[sz * T.nx + sx];
    if (zoneOf(x, y, z, ...n, a, b) !== all) throw new Error(`the point ${[x, y, z]} is in zone ${all}, and its square says ${a} to ${b}`);
  }
  expect(found).toBeGreaterThan(10000);
  expect(T.rows.length).toBe(T.nx * T.nz + 4 * list.length);
  expect(boxes.map((b) => b.to - b.from).reduce((a, b) => a + b)).toBe(list.length);
});
