// The ground of the map without a canvas (src/map/): the names of `init`, and the pen that makes triangles of the calls of a 2D context.
import { expect, test } from 'bun:test';
import { createGround } from '../src/map/ground.js';
import { DRAWING, GROUP, MESH, PIXELS, Sheet, triangles } from '../src/map/pen.js';
import { MOST, MOST_FAR, difference } from '../../tools/map_ground.mjs';

/** The sum of the areas of the triangles, and the smallest one. */
function areas({ points, indices }) {
  let sum = 0, least = Infinity;
  for (let i = 0; i < indices.length; i += 3) {
    const [a, b, c] = [0, 1, 2].map((n) => [points[2 * indices[i + n]], points[2 * indices[i + n] + 1]]), area = Math.abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) / 2;
    sum += area; least = Math.min(least, area);
  }
  return { sum, least };
}
const square = (x, y, side, turn = 1) => (turn > 0 ? [x, y, x + side, y, x + side, y + side, x, y + side] : [x, y, x, y + side, x + side, y + side, x + side, y]);

/** The records of `bytes`. */
function records(bytes, from = 0, to = bytes.length) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength), u = (at) => view.getUint32(at, true), f = (at, n) => Array.from({ length: n }, (_, i) => view.getFloat32(at + 4 * i, true)), out = [];
  for (let at = from; at < to;) {
    const kind = u(at), size = u(at + 4), a = u(at + 8), b = u(at + 12), nv = u(at + 16), ni = u(at + 20);
    let o = at + 24;
    if (kind === PIXELS) out.push({ kind, id: a, w: b, h: nv, flags: ni, pixels: bytes.subarray(o, at + 8 + size) });
    else if (kind === DRAWING) out.push({ kind, id: a, w: b, h: nv, inner: records(bytes, o, at + 8 + size) });
    else if (kind === GROUP) {
      const r = { kind, colour: f(o, 4), mask: { points: f(o + 16, 2 * a), indices: Array.from({ length: b }, (_, i) => u(o + 16 + 8 * a + 4 * i)) } };
      o += 16 + 8 * a + 4 * b;
      r.points = f(o, 2 * nv);
      r.indices = Array.from({ length: ni }, (_, i) => u(o + 8 * nv + 4 * i));
      expect(o + 8 * nv + 4 * ni).toBe(at + 8 + size);
      expect(Math.max(-1, ...r.indices)).toBeLessThan(nv);
      expect(Math.max(-1, ...r.mask.indices)).toBeLessThan(a);
      out.push(r);
    } else {
      const r = { kind, texture: a, flags: b, points: f(o, 2 * nv), colours: f(o + 8 * nv, 4 * nv) };
      o += 24 * nv;
      if (r.texture) { r.uvs = f(o, 2 * nv); o += 8 * nv; }
      r.indices = Array.from({ length: ni }, (_, i) => u(o + 4 * i));
      expect(o + 4 * ni).toBe(at + 8 + size);
      expect(Math.max(-1, ...r.indices)).toBeLessThan(nv);
      out.push(r);
    }
    at += 8 + size;
    expect(at).toBeLessThanOrEqual(to);
  }
  return out;
}
const pen = (w = 100, h = 100) => { const sheet = new Sheet(w, h), g = sheet.getContext('2d'); g.lineJoin = 'round'; return { sheet, g }; };
const path = (g, lines) => { g.beginPath(); for (const p of lines) for (let i = 0; i < p.length; i += 2) g[i ? 'lineTo' : 'moveTo'](p[i], p[i + 1]); };

test('a ring with a hole and a ring that crosses itself become triangles that do not overlap', () => {
  // a hole turns the other way: a canvas leaves it empty
  expect(areas(triangles([square(0, 0, 10), square(3, 3, 4, -1)])).sum).toBeCloseTo(84, 9);
  // two rings that turn the same way lie on each other: one area, not two
  expect(areas(triangles([square(0, 0, 10), square(5, 5, 10)])).sum).toBeCloseTo(175, 9);
  expect(areas(triangles([square(0, 0, 10), square(5, 5, 10)], 'evenodd')).sum).toBeCloseTo(150, 9);
  // a bow: the two halves turn against each other, both are filled
  const bow = triangles([[0, 0, 10, 10, 10, 0, 0, 10]]);
  expect(areas(bow).sum).toBeCloseTo(50, 9);
  expect(areas(bow).least).toBeGreaterThan(0);
});

test('a transparent line covers itself once', () => {
  const { sheet, g } = pen();
  g.strokeStyle = 'rgba(200,100,50,.5)'; g.lineWidth = 10;
  path(g, [[10, 50, 90, 50], [50, 10, 50, 90]]);
  g.stroke();
  const [cross, ...more] = records(sheet.bytes());
  expect([more.length, cross.kind]).toEqual([0, MESH]);
  expect(areas(cross).sum).toBeCloseTo(2 * 80 * 10 - 100, 6);      // the middle square counts once
  expect(cross.colours.slice(0, 4).map((v) => +v.toFixed(3))).toEqual([0.784, 0.392, 0.196, 0.5]);
  // an opaque line needs no care: its parts lie on each other
  g.strokeStyle = '#102030';
  g.stroke();
  expect(areas(records(sheet.bytes())[0]).sum - areas(cross).sum).toBeCloseTo(2 * 80 * 10, 6);
});

test('a transparent line of many parts goes into a group: the line opaque, the alpha for the whole canvas', () => {
  const { sheet, g } = pen(2000, 100);
  g.strokeStyle = 'rgba(255,0,0,.5)'; g.lineWidth = 4;
  path(g, [Array.from({ length: 1602 }, (_, i) => (i % 2 ? 50 + 10 * ((i >> 1) % 2) : 10 + i))]);
  g.stroke();
  const [line, ...more] = records(sheet.bytes());
  expect([more.length, line.kind]).toEqual([0, GROUP]);
  expect(line.colour).toEqual([1, 0, 0, 0.5]);
  expect(areas(line.mask).sum).toBeCloseTo(2006 * 106, 3);      // the canvas with its rim
  expect(line.indices.length).toBeGreaterThan(3 * 600);
});

test('a clip is the mask of the group of the line', () => {
  const { sheet, g } = pen();
  path(g, [square(20, 20, 60)]);
  g.closePath();
  g.save(); g.clip();
  g.strokeStyle = 'rgba(0,0,255,.25)'; g.lineWidth = 20;
  g.stroke();
  g.restore();
  const [line] = records(sheet.bytes());
  expect(line.kind).toBe(GROUP);
  expect(line.colour).toEqual([0, 0, 1, 0.25]);
  expect(areas(line.mask).sum).toBeCloseTo(60 * 60, 6);
  expect(areas(line).sum).toBeGreaterThan(4 * 60 * 20);      // the 4 sides with their joints, also outside the square
  // after `restore` a line is whole again
  g.stroke();
  expect(records(sheet.bytes())[1].kind).toBe(MESH);
  // nothing of the clip in the canvas: no line
  const far = pen();
  path(far.g, [square(300, 300, 60)]);
  far.g.clip();
  far.g.strokeStyle = '#ffffff';
  path(far.g, [[0, 0, 100, 100]]);
  far.g.stroke();
  expect(far.sheet.bytes().length).toBe(0);
});

test('a line gives only its parts in the canvas', () => {
  const { sheet, g } = pen();
  g.strokeStyle = '#ffffff'; g.lineWidth = 4;
  // the box of this piece covers the canvas, the piece is far from it
  path(g, [[-1000, 500, 500, -1000]]);
  g.stroke();
  expect(sheet.bytes().length).toBe(0);
  // a long piece through the canvas: no number is large
  path(g, [[-1e6, 50, 1e6, 50]]);
  g.stroke();
  const [line] = records(sheet.bytes());
  expect(Math.max(...line.points.map(Math.abs))).toBeLessThan(120);
  expect(areas(line).sum).toBeGreaterThan(100 * 4);
});

test('dashes are cut at the box, and their pattern goes on behind it', () => {
  const { sheet, g } = pen();
  g.strokeStyle = '#ffffff'; g.lineWidth = 2; g.setLineDash([6, 4]);
  path(g, [[-100000, 50, 100000, 50]]);
  g.stroke();
  const [dashes] = records(sheet.bytes()), xs = dashes.points.filter((_, i) => i % 2 === 0);
  // 100 px with a rim: about 11 dashes of 4 corners, not 20 000
  expect(dashes.points.length / 8).toBeGreaterThanOrEqual(10);
  expect(dashes.points.length / 8).toBeLessThanOrEqual(13);
  // the line begins at −100000: a dash begins at each multiple of 10
  expect(xs.every((x) => Math.abs(x % 10) < 1e-3 || Math.abs(Math.abs(x % 10) - 6) < 1e-3 || x < 0 || x > 100)).toBe(true);
});

test('what the pen does not know fails aloud', () => {
  const { g } = pen();
  expect(() => g.arc(50, 50, 10, 0, 1)).toThrow('only a whole circle');
  g.lineJoin = 'miter';
  path(g, [[0, 0, 10, 10]]);
  expect(() => g.stroke()).toThrow('only round joints');
  expect(() => { g.fillStyle = 'hsl(10 20% 30%)'; g.fill(); }).not.toThrow();      // nothing to fill
  path(g, [square(0, 0, 10)]);
  expect(() => g.fill()).toThrow('colour');
});

// ---------------------------------------------------------------- the ground with a small territory
const dm = (list) => list.map((v) => 10 * v);
const files = () => {
  const nx = 16, nz = 16, bin = new Int16Array(5 + nx * nz);
  bin.set([-64, -64, 8, nx, nz]);
  for (let i = 0; i < nx * nz; i++) bin[5 + i] = 1000 + 20 * (i % nx);
  const meta = {
    fence: [[-50, -50], [50, -50], [50, 50], [-50, 50]],
    water: [{ name: 'Pond', rings: [dm([-30, 10, -10, 10, -10, 30, -30, 30])] }],
    roads: [{ cls: 'main', w: 6, pts: dm([-60, 0, 60, 0]) }, { cls: 'path', w: 1, pts: dm([0, -40, 0, 40]) }],
    rails: [{ pts: dm([-60, -30, 60, -30]) }],
    houses: [{ p: dm([20, 10, 30, 10, 30, 18, 20, 18]), t: 'h', y: [100, 106] }, { p: dm([36, 10, 40, 10, 40, 14]), t: 'g', y: [100, 103], gone: true }],
    places: [{ name: 'Inside', x: 0, z: 0, n: 50 }, { name: 'Outside', x: 500, z: 0, n: 50 }],
    spots: [{ name: 'Spot', x: 5, z: 5, r: 10 }],
  };
  const cover = {
    areas: { home: [], work: [], meadow: [], orchard: [], scrub: [dm([-45, -45, -35, -45, -35, -35])], field: [dm([10, 25, 45, 25, 45, 45, 10, 45])], forest: [dm([-45, 35, -35, 35, -35, 45, -45, 45])] },
    streams: [dm([40, -45, 45, -20])], rows: [dm([-40, -10, 40, -10])],
    streets: [['Main street', 'main', dm([-600, 0, 600, 0])], ['Lane', 'street', dm([0, -40, 0, 40])]],
  };
  const text = (o) => new TextEncoder().encode(JSON.stringify(o)).buffer;
  return { 'town_relief.bin': bin.buffer, 'town_meta.json': text(meta), 'town_cover.json': text(cover) };
};
const INIT = { op: 'init', houses: [{ p: [-20, -25, -8, -25, -8, -18, -20, -18], height: 15 }], pond: [[14, -24], [20, -24], [20, -18]], park: [[30, -40], [44, -40], [44, -30]], trees: [5, -20, 2.5] };
const ground = (canvas) => { const all = files(); return createGround({ canvas, load: async (name) => all[name] }); };

test('the names of `init` need no canvas', async () => {
  const g = ground(() => { throw new Error('a canvas'); });
  const got = JSON.parse(new TextDecoder().decode(await g.names(INIT)));
  expect(got.fence.length).toBe(4);
  expect(got.places.map((p) => p.name)).toEqual(['Inside']);      // only inside the fence
  expect(got.spots.map((p) => p.name)).toEqual(['Spot']);
  // a long street has a name each 420 m; the main one comes first
  expect(got.streets.map((s) => s.name)).toEqual(['Main street', 'Main street', 'Main street', 'Lane']);
  expect(got.streets[3].angle).toBeCloseTo(Math.PI / 2, 6);
  expect(got.waters).toEqual([expect.objectContaining({ name: 'Pond' })]);
  expect(Math.hypot(got.waters[0].x + 20, got.waters[0].z - 20)).toBeLessThan(3);      // the widest place of the pond is its middle
  expect(() => g.pictures()).toThrow('a canvas');      // only they need one
});

test('a tile for the app: each picture comes once, before its use, and the least width of a road is in px of the screen', async () => {
  const g = ground((w, h) => new Sheet(w, h));
  await g.init(INIT);
  const tile = (L, i, k, ratio) => records(g.tile({ L, i, k, n: 512, ratio }).bytes());
  const near = tile(2, -1, -1, 1), kinds = (list) => list.map((r) => r.kind);
  // the relief, its light, the fog, the patterns and the paper come first
  const first = near.findIndex((r) => r.kind === MESH || r.kind === GROUP), known = new Set(near.slice(0, first).map((r) => r.id));
  expect(kinds(near.slice(0, first)).every((k) => k === PIXELS || k === DRAWING)).toBe(true);
  expect(kinds(near.slice(first)).every((k) => k === MESH || k === GROUP)).toBe(true);
  expect(near.filter((r) => r.kind === PIXELS).length).toBeGreaterThanOrEqual(4);
  expect(near.some((r) => r.kind === DRAWING && r.inner.length > 0)).toBe(true);      // the crowns of the wood
  for (const r of near.slice(first)) if (r.texture) expect(known.has(r.texture)).toBe(true);
  // the colours of a picture are multiplied by its alpha
  for (const r of near) if (r.kind === PIXELS) for (let i = 0; i < r.pixels.length; i += 4) if (Math.max(r.pixels[i], r.pixels[i + 1], r.pixels[i + 2]) > r.pixels[i + 3]) throw new Error(`picture ${r.id} at ${i}`);
  // the game has them now: a tile with the same things brings none
  expect(tile(2, -1, -1, 1).every((r) => r.kind === MESH || r.kind === GROUP)).toBe(true);
  // the shore of the pond and the light of the fence are clipped: groups
  expect(near.some((r) => r.kind === GROUP)).toBe(true);
  // far away the main road has 1.9 px of the page: 4 m for a px, so 7.6 m and not its 6 m. With 2 px of the screen for a px of the page it has 3.8 px.
  const road = [0.863, 0.725, 0.459], wide = (ratio) => {
    const ys = [];
    for (const r of tile(-2, -1, -1, ratio)) if (r.kind === MESH && !r.texture) for (let n = 0; n < r.points.length / 2; n++) if (road.every((v, c) => Math.abs(r.colours[4 * n + c] - v) < 0.002) && r.colours[4 * n + 3] === 1 && r.points[2 * n] > 400 && r.points[2 * n] < 500) ys.push(r.points[2 * n + 1]);
    return Math.max(...ys) - Math.min(...ys);
  };
  expect(wide(1)).toBeCloseTo(1.9, 3);
  expect(wide(2)).toBeCloseTo(3.8, 3);
});

test('the measure of tools/map_ground.mjs finds a line that is missing and a colour that is wrong, not the edges', () => {
  const n = 512, flat = () => { const px = new Uint8Array(n * n * 4); for (let i = 0; i < px.length; i += 4) px.set([90, 100, 70, 255], i); return px; };
  const a = flat(), line = flat(), tint = flat(), edges = flat();
  for (let x = 0; x < n; x++) for (const y of [200, 201]) line.set([220, 185, 117, 255], 4 * (y * n + x));      // a road of 2 px
  for (let i = 0; i < tint.length; i += 4) tint[i] += 3;
  for (let x = 0; x < n; x++) for (const y of [100, 300]) edges.set([110, 118, 85, 255], 4 * (y * n + x));      // two edges, each a little lighter
  const fails = (d) => d.mean > MOST || 100 * d.far > MOST_FAR;
  expect(fails(difference(a, a))).toBe(false);
  expect(fails(difference(a, edges))).toBe(false);
  expect(fails(difference(a, line))).toBe(true);
  expect(difference(a, line).mean).toBeLessThan(MOST);      // the mean alone does not see a thin line
  expect(fails(difference(a, tint))).toBe(false);
  for (let i = 0; i < tint.length; i += 4) tint[i + 1] += 2;      // (3 + 2 + 0) / 3 = 1.67
  expect(fails(difference(a, tint))).toBe(true);
});
