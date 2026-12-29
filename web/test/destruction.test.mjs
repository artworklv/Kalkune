// The rules of the holes, the craters and the balconies against the old game (fixtures/holes.json, tools/old_holes.mjs), and the
// faces that the physics gets.
import { beforeAll, describe, expect, test } from 'bun:test';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { createDestruction } from '../src/destruction/index.js';
import { HOUSES, POINTS, balconyHoles, crateredPoints, cratersOf, holesOf, pointsOf, unbits } from './holes.mjs';

const ROOT = join(import.meta.dir, '../..'), PACK = join(ROOT, 'build/site/models');
const old = await Bun.file(join(import.meta.dir, 'fixtures/holes.json')).json();
const floats = (s) => new Float32Array(Uint8Array.from(Buffer.from(s, 'base64')).buffer);
let bodies, meta, kv;
const world = () => createDestruction(meta, kv, bodies);
const read = (buf) => { const n = new DataView(buf).getUint32(0, true), base = (4 + n + 3) & ~3; return { doc: JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 4, n))), floats: ([at, size]) => new Float32Array(buf, base + at, size / 4) }; };

// the models are not in git: `tools/models.mjs native` makes them (check.sh)
describe.if(existsSync(PACK))('destruction', () => {
  beforeAll(async () => {
    const pack = read(await Bun.file(PACK).arrayBuffer());
    bodies = pack.doc.collision.map((c) => ({ ...c, faces: pack.floats(c.faces) }));
    meta = await Bun.file(join(ROOT, 'build/raw/k16_meta.json')).json();
    kv = await Bun.file(join(ROOT, 'build/raw/kvartal.json')).json();
  });

  test('solid and cut points of each house are those of the old game', () => {
    const W = world();
    for (const [i, name] of HOUSES.entries()) {
      const H = W.insts[i], holes = holesOf(H.plan, i), points = pointsOf(H.plan, holes, i), want = unbits(old.houses[name].cut, POINTS), sdf = floats(old.houses[name].sdf);
      for (const h of holes) H.push(...h);
      let differ = 0;
      points.forEach(([x, y, z, ny], k) => { if (H.sdf(x, y, z) < H.rule.at(ny, [x, y, z]) !== want[k]) differ++; });
      expect({ name, differ }).toEqual({ name, differ: 0 });
      points.slice(0, 500).forEach(([x, y, z], k) => expect(H.sdf(x, y, z)).toBeCloseTo(sdf[k], 3));
      expect(want.filter(Boolean).length).toBeGreaterThan(1000);
    }
  });

  test('the cut faces of the physics end where the rule says', () => {
    const W = world();
    for (const [i, name] of HOUSES.entries()) {
      const H = W.insts[i];
      for (const h of holesOf(H.plan, i, 12)) { const [x, z] = H.world(h[0], h[2]); W.ask({ op: 'blast', hole: [x, h[1] + H.y, z, h[3]], crater: null }); }
      let tested = 0, wrong = 0;
      for (const s of W.solids.list.values()) {
        if (s.house !== i || s.yard) continue;
        W.solids.facesOf(s);
        if (!s.cut || tested > 6000) continue;
        const f = W.solids.facesOf(s);
        for (let k = 0; k < f.length; k += 9) {
          const [a, b, c] = [0, 3, 6].map((q) => [f[k + q], f[k + q + 1], f[k + q + 2]]), e = [0, 1, 2].map((q) => b[q] - a[q]), g = [0, 1, 2].map((q) => c[q] - a[q]);
          const n = [e[1] * g[2] - e[2] * g[1], e[2] * g[0] - e[0] * g[2], e[0] * g[1] - e[1] * g[0]], l = Math.hypot(...n);
          if (l < 1e-4) continue;
          const m = [0, 1, 2].map((q) => (a[q] + b[q] + c[q]) / 3), [x, z] = H.local(m[0], m[2]), p = [x, m[1] - H.y, z], depth = H.rule.at(n[1] / l, p);
          tested++;
          if (H.sdf(...p) < depth - 0.12) wrong++;
        }
      }
      expect({ name, wrong }).toEqual({ name, wrong: 0 });
      expect(tested).toBeGreaterThan(300);
    }
  });

  test('balconies break with the same lists of holes', () => {
    old.balconies.forEach((want, seed) => {
      const W = world(), H = W.insts[0];
      for (const h of balconyHoles(H.plan, seed)) W.ask({ op: 'blast', hole: h, crater: null });
      expect({ seed, broken: H.balconies.filter((b) => b.broken).map((b) => b.i) }).toEqual({ seed, broken: want });
    });
  });

  test('a list of holes at once breaks the same balconies as one by one, and their pieces lie on the ground', () => {
    const W = world(), holes = balconyHoles(W.insts[0].plan, 2), answer = read(W.ask({ op: 'state', holes, craters: [] })).doc;
    expect(answer.breaks.length).toBeGreaterThan(5);
    for (const b of answer.breaks) for (const p of b.pieces) expect(p.rest.at[1]).toBeLessThan(16);
    const low = answer.breaks.flatMap((b) => b.pieces.map((p) => p.rest.at[1]));
    expect(Math.min(...low)).toBeGreaterThan(-3);
  });

  test('the hole of a burrow: open, and healed between two craters', () => {
    const W = world(), T = W.terrain, at = [24, -0.96, -9], y0 = T.surfaceY(24, -9), at2 = (dx, dz) => T.surfaceY(24 + dx, -9 + dz);
    const beside = [[21.4, -0.95, -9, 1.5], [26.9, -0.95, -8, 1.2]];
    for (const c of beside) W.ask({ op: 'blast', hole: null, crater: c });
    const points = Array.from({ length: 900 }, (_, i) => [(i % 30) / 3 - 5, Math.floor(i / 30) / 3 - 5]), before = points.map(([a, b]) => at2(a, b)), holes = points.map(([a, b]) => T.dugAt(24 + a, -9 + b));
    const open = read(W.ask({ op: 'burrow', id: 7, at, r: 0.7 })).doc;
    expect(open.soil.length).toBeGreaterThan(0);
    expect(y0 - at2(0, 0)).toBeGreaterThan(0.5);
    expect(T.dugAt(24, -9)).toBe(true);
    // the soil that the page draws (burrow.gdshader) lies over the cut
    for (let u = 0; u < 1; u += 0.05) expect(at2(0.55 * u, 0) - y0).toBeLessThan(-0.55 * (1 - u ** 5) + 0.03);
    // a new state of the map (a player joins again) leaves the hole open
    W.ask({ op: 'state', holes: [], craters: beside });
    expect(y0 - at2(0, 0)).toBeGreaterThan(0.5);
    const healed = read(W.ask({ op: 'burrow', id: 7 })).doc;
    expect(healed.solids.length + healed.soil.length).toBeGreaterThan(0);
    points.forEach(([a, b], i) => { expect(Math.abs(at2(a, b) - before[i])).toBeLessThan(0.005); expect(T.dugAt(24 + a, -9 + b)).toBe(holes[i]); });
    W.ask({ op: 'state', holes: [], craters: [] });
    expect(at2(0, 0)).toBeCloseTo(y0, 4);
    expect(T.dugAt(24, -9)).toBe(false);
  });

  test('the craters are the old height map', () => {
    const W = world(), T = W.terrain, list = cratersOf(), points = crateredPoints(list), height = floats(old.surface), dug = unbits(old.dug, POINTS);
    list.forEach(([x, up, z, r], i) => {
      const y = T.surfaceY(x, z) + up, c = T.crater(x, y, z, r), want = old.craters[i];
      expect(y).toBeCloseTo(want[0], 3);
      expect(!!c).toBe(want.length > 1);
      if (c) { expect(c.A).toBeCloseTo(want[1], 3); expect(c.D).toBeCloseTo(want[2], 3); expect(c.kind).toBe(want[3]); }
    });
    let worst = 0, differ = 0;
    points.forEach(([x, z], i) => { worst = Math.max(worst, Math.abs(T.surfaceY(x, z) - height[i])); if (T.dugAt(x, z) !== dug[i]) differ++; });
    expect(worst).toBeLessThan(0.005);      // two faces of the ground at one texel
    expect(differ).toBeLessThan(3);
    expect(dug.filter(Boolean).length).toBeGreaterThan(300);
  });

  test('a large answer comes in parts', () => {
    const W = world(), holes = Array.from({ length: 60 }, (_, i) => [2 + i, 1.2 + 2.8 * (i % 5), i % 2 ? 0 : 9.8, 1.5]), seen = new Set();
    let a = read(W.ask({ op: 'state', holes, craters: [] })).doc, parts = 1;
    for (; ; parts++) {
      for (const s of a.solids) { expect(seen.has(s.id)).toBe(false); seen.add(s.id); }
      if (!a.more) break;
      a = read(W.ask({ op: 'more' })).doc;
    }
    expect(parts).toBeGreaterThan(1);
    expect(seen.size).toBeGreaterThan(200);
  });

  test('a restored house has its whole faces again', () => {
    const W = world();
    const cut = read(W.ask({ op: 'blast', hole: [20, 4.2, 0, 1.5], crater: [24, -0.95, -9, 1.5] })).doc.solids.map((s) => s.id).sort();
    const back = read(W.ask({ op: 'restore', house: -1 }));
    expect(back.doc.solids.map((s) => s.id).sort()).toEqual(cut);
    for (const s of back.doc.solids) expect(back.floats(s.faces).length).toBe(bodies[s.id].faces.length);
  });
});
