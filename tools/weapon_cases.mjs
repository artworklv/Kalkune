#!/usr/bin/env bun
// The expected values of game/tests/test_weapons.gd: runs the arsenal and the ballistics of the old game.
//   weapon_cases.mjs <web of kalkune-16>  →  game/tests/data/weapons.json
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const web = resolve(process.argv[2]);
await import(pathToFileURL(join(web, 'test/glob.mjs')));
const load = (n) => import(pathToFileURL(join(web, 'src', n)));
const B = await load('ballistics.js'), A = await load('arsenal.js'), F = await load('grenadeFlight.js'), { rng } = await load('noise.js');
const THREE = await import(pathToFileURL(join(web, 'node_modules/three/build/three.module.js')));
const V = (x, y, z) => new THREE.Vector3(x, y, z), list = (v) => [v.x, v.y, v.z];
const seed = rng(77), pick = (a) => a[Math.floor(seed() * a.length)];
const out = {};

// each gun as built, and 12 random builds
out.guns = A.GUNS.flatMap((_, w) => Array.from({ length: 13 }, (__, i) => {
  const m = i ? A.SLOTS.map((___, s) => pick(A.options(w, s))) : A.defaultMods(w), e = A.effective(w, m);
  return { w, m, dmg: e.dmg, range: e.range, reload: e.reload, mag: e.mag, cd: e.cd, hip: e.hip ?? 0, ads: e.ads ?? 0, heat: e.heat ?? 0, ads_time: e.adsTime ?? 0, fov: e.fov ?? 0,
    move: e.move, keep: e.keep, v0: e.v0 ?? 0, quiet: e.quiet, pierce: e.pierce, tracer: e.tracer, bipod: e.bipod, flash: e.flash, angle: e.angle, kick: e.kick ?? [0, 0, 0], scope: e.scope?.id ?? '' };
}));
out.options = A.GUNS.map((_, w) => A.SLOTS.map((__, s) => A.options(w, s)));
out.free = A.FREE_GUNS;
const kits = [null, {}, { k: [1, 2, 0] }, { k: [1, 1, 0] }, { k: [7, 13, 6] }, { k: [0, 1, 2] }, { k: [3, 4, 0] }, { k: [12, 8, 5], m: A.GUNS.map(() => [1, 1, 1, 1, 1, 1, 1]) }, { k: [99, 1, 0], m: [[4], 'x', null, [6, 6, 6, 6, 6, 6, 6]] },
  { m: A.GUNS.map(() => [6, 2, 3, 2, 1, 3, 5]) }];
out.kits = kits.flatMap((kit) => [-1, A.FREE_GUNS].map((own) => ({ kit, own, out: A.sanitizeKit(kit, own) })));
out.effects = A.GUNS.flatMap((_, w) => (w === A.C4 ? [] : A.SLOTS.flatMap((__, s) => A.options(w, s).map((v) => ({ w, s, v, good: A.effectTexts(w, s, v).map((x) => x.good) })))));

// the flight of each round: the place at 5 times, in steps of 1/60 s
out.flights = A.GUNS.flatMap((_, w) => {
  if (!A.isBullet(w)) return [];
  const e = A.effective(w), p = V(0, 0, 0), v = V(Math.cos(0.1) * e.v0, Math.sin(0.1) * e.v0, 0), at = [];
  for (let i = 1; i <= 75; i++) { B.stepBullet(p, v, e.k, 1 / 60); if (i % 15 === 0) at.push([...list(p), ...list(v)]); }
  return [{ w, at }];
});

const rolls = () => { const a = Array.from({ length: 4 }, seed); let i = 0; return { a, next: () => a[i++] }; };
const wayAt = (deg) => { const a = deg * Math.PI / 180, t = seed() * 6.28; return V(Math.cos(a) * Math.cos(t), -Math.sin(a), Math.cos(a) * Math.sin(t)); };
out.ricochets = [...Object.keys(B.RICOCHET), 'glass'].flatMap((surface) => [0.5, 3, 7, 11, 15, 19, 25, 29, 40, 90].map((deg) => {
  const d = wayAt(deg), n = V(0, 1, 0), r = rolls(), way = V(0, 0, 0), keep = B.bulletRicochet(d, n, surface, r.next, way);
  return { surface, d: list(d), rolls: r.a, keep, way: list(way) };
}));
out.glances = [1, 5, 7.9, 9, 11, 13, 15, 17, 18.1, 60].flatMap((deg) => Array.from({ length: 4 }, () => {
  const d = wayAt(deg), r = rolls(), way = V(0, 0, 0), ok = B.rocketGlance(d, V(0, 1, 0), r.next, way);
  return { d: list(d), rolls: r.a, ok, way: list(way) };
}));
const R = { speed: 294, life: 4.5, radius: 5, hole: 1.5, v0: 115, ignite: 11 / 115, burn: 0.4, drag: 0.00088 };
out.rocket = Array.from({ length: 46 }, (_, i) => i / 10).concat(0.05, 0.0956, 0.4957).map((t) => ({ t, stage: B.rocketStage(R, t), dist: B.rocketDist(R, t), speed: B.rocketSpeed(R, t), back: B.rocketTime(R, B.rocketDist(R, t)) }));

// grenades over a floor at 0 and a wall at x = 10
const world = (surface) => (o, d, len) => {
  const floor = d.y < 0 ? o.y / -d.y : Infinity, wall = d.x > 0 ? (10 - o.x) / d.x : Infinity, dist = Math.min(floor, wall);
  if (dist > len) return { surface: null };
  return { dist, surface, point: o.clone().addScaledVector(d, dist), normal: floor < wall ? V(0, 1, 0) : V(-1, 0, 0) };
};
out.grenades = ['asphalt', 'grass'].flatMap((surface) => [[12, 5, 0], [4, 7, 9], [0, 2, 17]].map((v) => {
  const b = { p: V(0, 1.7, 0), v: V(...v), r: 0.028, hard: 0.36, rest: false };
  let bounces = 0;
  const at = [];
  for (let i = 1; i <= 456; i++) { if (F.stepFlight(b, 1 / 120, world(surface))) bounces++; if (i % 114 === 0) at.push(list(b.p)); }
  return { surface, v, bounces, rest: b.rest, at };
}));
// the noise that lays the pieces round a crater
const N = await load("noise.js");
out.hashes = [[0, 0, 0], [2412, -907, -91], [-31000, 45021, 830]].map((v) => ({ v, hash: N.pcg(...v), rolls: ((r) => [r(), r(), r(), r()])(N.rng(N.pcg(...v))) }));
await Bun.write(new URL('../game/tests/data/weapons.json', import.meta.url).pathname, `${JSON.stringify(out)}\n`);
