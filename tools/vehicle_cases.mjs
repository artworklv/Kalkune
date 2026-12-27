#!/usr/bin/env bun
// The expected values of game/tests/test_vehicles.gd: runs the gearbox (drive.js), the dents (dent.js) and the numbers of the
// BTR (btr.js) of the old game.
//   vehicle_cases.mjs <web of kalkune-16>  →  game/tests/data/vehicles.json
import { writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const web = resolve(process.argv[2]), src = `${web}/src`;
await import(`${web}/test/glob.mjs`);
const { CAR_ENGINE, drive, newDrive, pull, steer } = await import(`${src}/drive.js`);
const { bend } = await import(`${src}/dent.js`);
const { BTR_ENGINE, NIBBLE } = await import(`${src}/btr.js`);
let seed = 7;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;

// a mass on a road with a slope: the pedals of each second, and every 15th step of the answer
function run(E, mass, drag, roll) {
  const D = newDrive(E), keys = [], out = [];
  let v = 0;
  for (let i = 0; i < 60 * 60; i++) {
    if (i % 60 === 0) {
      const kind = Math.floor(rnd() * 8);
      keys.push([kind < 5 ? 1 : 0, kind === 5 ? 1 : 0, kind === 6 ? 1 : 0, [-1, 0, 1][Math.floor(rnd() * 3)], (rnd() - 0.4) * 0.12]);
    }
    const [throttle, brake, foot, key, slope] = keys.at(-1);
    const load = drag * v * Math.abs(v) + roll + slope * mass * 9.81;
    const { force, brake: b } = drive(D, { throttle, brake, foot }, v, load, true, true, 1 / 60, E);
    steer(D, key, v, 0.1 * key, 1, 1 / 60, E);
    v += (force - load) / mass / 60;
    v -= Math.sign(v) * Math.min(Math.abs(v), b * 8 / 60);
    if (i % 15 === 14) out.push([D.gear, D.rpm, force, b, D.steer, v]);
  }
  return { mass, drag, roll, keys, out };
}
const dents = Array.from({ length: 24 }, () => {
  const a = rnd() * 2 * Math.PI, y = (rnd() - 0.5) * 0.4, l = Math.hypot(1, y);
  const dent = [(rnd() - 0.5) * 1.6, rnd() * 1.2, (rnd() - 0.5) * 4.2, Math.sin(a) / l, y / l, Math.cos(a) / l, 0.3 + 0.8 * rnd(), 6 + 24 * rnd()];
  const points = Array.from({ length: 20 }, () => {
    const p = [dent[0] + (rnd() - 0.5) * 1.4, dent[1] + (rnd() - 0.5), dent[2] + (rnd() - 0.5) * 1.4], r = {};
    const deep = bend(dent, ...p, r);
    return [...p, r.x, r.y, r.z, deep];
  });
  return { dent, points };
});
writeFileSync(new URL('../game/tests/data/vehicles.json', import.meta.url), JSON.stringify({
  car: run(CAR_ENGINE, 1100, 0.64, 162), btr: run(BTR_ENGINE, 13600, 3.3, 2900),
  pull: [0, 1, 2, 3, 4].map((g) => [1, 8, 20, 40].map((v) => pull(g, v))), nibble: NIBBLE, dents,
}, (_, x) => (typeof x === 'number' ? Math.round(x * 1e6) / 1e6 : x)));
