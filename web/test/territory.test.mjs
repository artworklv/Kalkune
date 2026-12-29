import { expect, test } from 'bun:test';
import { readFileSync } from 'node:fs';
import { layerOf, OPAQUE } from '../src/territory/materials.js';
import { paint } from '../src/territory/far.js';
import { address } from '../src/territory/store.js';
import { packHouses } from '../src/territory/houses.js';
import { surfaces } from '../src/territory/surface.js';
import { lowerBeds } from '../src/territory/tile.js';
import { packInstances } from '../src/territory/things.js';
import { createPack } from '../src/pack.js';

const names = (file) => { const b = readFileSync(new URL(`../../models/${file}`, import.meta.url)); return JSON.parse(b.subarray(20, 20 + b.readUInt32LE(12)).toString()).materials.map((m) => m.name); };

test('each material of the parts has a shader, and its number once', () => {
  expect(new Set(OPAQUE).size).toBe(OPAQUE.length);
  for (const n of [...names('town_parts.glb'), ...names('detail_parts.glb'), ...names('town_far.glb'), ...names('site_roads.glb')]) expect(layerOf(n)).toMatch(/^[a-z]+$/);
});

test('a streamed file has the hash of its content in its name', () => {
  expect(address('https://host/town', 'water/w_11_5.glb')).toMatch(/^https:\/\/host\/town\/files\/w_11_5\.[0-9a-f]{16}\.glb$/);
  expect(() => address('https://host/town', 'detail/none.glb')).toThrow();
});

test('a large mesh is parted, and no triangle is lost', () => {
  const n = 300, pos = [], idx = [];
  for (let i = 0; i <= n; i++) for (let k = 0; k <= n; k++) pos.push(i, 0, k);
  for (let i = 0; i < n; i++) for (let k = 0; k < n; k++) { const a = i * (n + 1) + k; idx.push(a, a + 1, a + n + 2, a, a + n + 2, a + n + 1); }
  const parts = surfaces([{ pos: Float32Array.from(pos), nor: null, uv: null, col: null, idx: Uint32Array.from(idx) }], () => {});
  expect(parts.length).toBe(4);
  expect(parts.reduce((s, p) => s + p.indices, 0)).toBe(idx.length);
  for (const p of parts) expect(Math.max(...p.i.slice(0, 999))).toBeLessThan(p.vertices);
});

test('a gate is two leaves at their hinges, closed; a wicket stands open', () => {
  const pack = createPack(), { entries } = packInstances(pack, [[{ yg_sheet: [[10, 1, 20, 0, 1]], yw_sheet: [[0, 0, 0, -1.35, 1]] }, null]]);
  expect(entries.map((e) => e.part)).toEqual(['yg_sheet#0', 'yg_sheet#1', 'yw_sheet#0']);
  const buf = pack.finish({ entries }), n = new DataView(buf).getUint32(0, true), base = (4 + n + 3) & ~3;
  const row = (e) => new Float32Array(buf, base + e.rows[0], 12);
  // both leaves of the closed gate lie in the row of the part: the same frame
  for (const e of entries.slice(0, 2)) { const m = row(e); expect(m[0]).toBeCloseTo(1); expect([m[3], m[7], m[11]].map((v) => +v.toFixed(4))).toEqual([10, 1, 20]); }
  expect(Math.atan2(-row(entries[2])[8], row(entries[2])[0])).toBeCloseTo(-1.5);
});

test('a house round a court carries the rectangles under its roofs, the others carry nothing more', () => {
  const house = (id, more) => ({ id, kind: 'home', y0: 0, ye: 3, top: 5, box: [0, 0, 9, 9], rect: [4, 4, 0.5, 8, 8], rooms: [], panes: [], doors: [], chunks: [], ...more });
  const packed = (houses) => {
    const pack = createPack(), doc = packHouses(pack, houses, new Map(houses.map((h) => [h.id, [0, 0]]))), buf = pack.finish({}), n = new DataView(buf).getUint32(0, true);
    return { doc, floats: ([at, bytes]) => [...new Float32Array(buf, ((4 + n + 3) & ~3) + at, bytes / 4)] };
  };
  expect(Object.keys(packed([house(1)]).doc)).not.toContain('roofs');
  const { doc, floats } = packed([house(1), house(7, { parts: [[1, 2, 0.5, 8, 2, 3], [5, 6, 0.5, 2, 8, 4]] })]);
  expect(floats(doc.roofs)).toEqual([7, 1, 2, 0.5, 8, 2, 3, 7, 5, 6, 0.5, 2, 8, 4]);
});

test('a bed is not over the ground: the heights of a bridge in it become those of the ground, a quay wall stays', () => {
  const tile = { x0: 0, z0: 0, size: 256 }, ground = new Float32Array(129 * 129).fill(-26);
  ground[10 * 129 + 11] = -15;      // a step of the ground at (22, 20)
  const bed = [5, -14, 5, 8, -30, 5, 21, -15.5, 20];
  expect(lowerBeds(bed, 3, ground, tile)).toBe(1);
  expect(bed).toEqual([5, -26, 5, 8, -30, 5, 21, -15.5, 20]);
  expect(lowerBeds([50, -20, 50], 3, ground.fill(NaN), tile)).toBe(0);
});

test('a far house has the colours of its walls and its roof, one without them the sand of before', () => {
  const colors = Uint8Array.from([0, 0, 0, 0, 0, 0, 255, 0, 0, 0, 255, 0]), pos = new Float32Array(6), col = (material) => [...paint({ material, pos, fid: [1, 0] }, colors).col].map((x) => +x.toFixed(3));
  expect(col('k16_town_far')).toEqual([1, 0, 0, 0.624, 0.546, 0.381]);
  expect(col('k16_town_roof_slate')).toEqual([0, 1, 0, 0.176, 0.176, 0.176]);
  const grass = { material: 'k16_town_grass', pos, fid: [1, 0] };
  expect(paint(grass, colors)).toBe(grass);
});
