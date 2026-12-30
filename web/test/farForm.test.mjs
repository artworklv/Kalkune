import { expect, test } from 'bun:test';
import { MeshoptSimplifier } from 'meshoptimizer';
import { existsSync } from 'node:fs';
import { FAR, buildSite, corners, farForm } from '../src/site.js';

const DIR = new URL('../../models/', import.meta.url).pathname;
await MeshoptSimplifier.ready;

/** A square ground of `n` x `n` cells of 1 m with waves of `high` m. */
function ground(n, high) {
  const pos = [], idx = [];
  for (let z = 0; z <= n; z++) for (let x = 0; x <= n; x++) pos.push(x, high * Math.sin(x * 1.3) * Math.cos(z * 0.9), z);
  for (let z = 0; z < n; z++) for (let x = 0; x < n; x++) { const a = z * (n + 1) + x; idx.push(a, a + n + 1, a + 1, a + 1, a + n + 1, a + n + 2); }
  return { pos, idx };
}

/** A box of `s` m at (x, y, z). */
function box({ pos, idx }, s, x, y, z) {
  const first = pos.length / 3;
  for (let k = 0; k < 8; k++) pos.push(x + (k & 1) * s, y + (k >> 1 & 1) * s, z + (k >> 2) * s);
  for (const [a, b, c, d] of [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]) idx.push(first + a, first + b, first + c, first + a, first + c, first + d);
  return first;
}

const far = ({ pos, idx }) => farForm(Uint32Array.from(idx), Float32Array.from(pos));

test('from afar the small things are gone and the large ones stay', () => {
  const mesh = ground(20, 0), small = [], large = box(mesh, 3, 5, 0.5, 5);
  for (let k = 0; k < 20; k++) small.push(box(mesh, 0.08, k, 1, 15));
  const used = new Set(far(mesh));
  for (const first of small) for (let k = 0; k < 8; k++) expect(used.has(first + k)).toBe(false);
  for (let k = 0; k < 8; k++) expect(used.has(large + k)).toBe(true);
});

test('of a mesh with small things only nothing is left', () => {
  const mesh = { pos: [], idx: [] };
  for (let k = 0; k < 20; k++) box(mesh, 0.08, k, 1, 15);
  expect(far(mesh).length).toBe(0);
  expect(far({ pos: mesh.pos.slice(0, 24), idx: mesh.idx.slice(0, 36) }).length).toBe(0);      // a few triangles too
});

test('the edge of the ground stays where it is, and no wave higher than the error goes', () => {
  const mesh = ground(24, 1.5), index = far(mesh);
  const at = (v) => mesh.pos.slice(3 * v, 3 * v + 3), used = [...new Set(index ?? mesh.idx)].map(at);
  for (const [x, z] of [[0, 0], [24, 0], [0, 24], [24, 24]]) expect(used.some((p) => p[0] === x && p[2] === z)).toBe(true);
  expect(Math.max(...used.map((p) => p[1]))).toBeGreaterThan(1.5 - 2 * FAR);
});

test('a small mesh stays as it is', () => {
  expect(far(ground(6, 0))).toBe(null);
});

test.skipIf(!existsSync(`${DIR}k16.glb`))('the walls of the yard have a far form, the ground has none: the sky came through its cracks', async () => {
  const file = (n) => Bun.file(DIR + n);
  const out = await buildSite(await file('k16.glb').arrayBuffer(), await file('kvartal.glb').arrayBuffer(), await file('k16_meta.json').json(), await file('kvartal.json').json());
  const { batches, materials } = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, new DataView(out).getUint32(0, true)))), ground = batches.filter((b) => materials[b.material].ground !== null && b.kind !== 'prop');
  expect(ground.length).toBeGreaterThan(20);
  expect(ground.filter((b) => b.lods)).toEqual([]);
  expect(batches.filter((b) => b.lods?.[0][0] === FAR).length).toBeGreaterThan(50);
  expect(batches.filter((b) => b.small).length).toBeGreaterThan(50);
  expect(ground.filter((b) => b.small)).toEqual([]);
}, 60000);

test('the mesh of a shadow has each corner once, and each triangle where it was', () => {
  // two boxes that touch, each face with 4 corners and its own normal, as they are drawn; the second one has another code for holes
  const face = (axis, side, x, code) => {
    const [a, b] = [(axis + 1) % 3, (axis + 2) % 3], pos = [], nor = [], cut = [];
    for (const [p, q] of [[0, 0], [1, 0], [1, 1], [0, 1]]) { const v = [0, 0, 0], n = [0, 0, 0]; v[axis] = side; v[a] = p; v[b] = q; n[axis] = side ? 1 : -1; pos.push(v[0] + x, v[1], v[2]); nor.push(...n); cut.push(code, 0); }
    return { pos, nor, cut };
  };
  const box = (x, code) => { const all = { pos: [], nor: [], cut: [], idx: [] }; for (let axis = 0; axis < 3; axis++) for (const side of [0, 1]) { const f = face(axis, side, x, code), first = all.pos.length / 3; for (const k of ['pos', 'nor', 'cut']) all[k].push(...f[k]); all.idx.push(first, first + 1, first + 2, first, first + 2, first + 3); }
    return { pos: Float32Array.from(all.pos), nor: Float32Array.from(all.nor), cut: Float32Array.from(all.cut), idx: Uint32Array.from(all.idx) }; };
  const list = [box(0, 1500), box(1, 1500), box(1, 2500)], out = corners(list);
  // walls: 8 corners a box, floors: 8 more; the 4 + 4 between the first two boxes are one; the third shares nothing
  expect(out.pos.length / 3).toBe(16 + 16 - 8 + 16);
  const at = (m, i) => [...m.pos.slice(3 * m.idx[i], 3 * m.idx[i] + 3), ...m.cut.slice(2 * m.idx[i], 2 * m.idx[i] + 2), Math.abs(m.nor[3 * m.idx[i] + 1]) < 0.5];
  let n = 0;
  for (const m of list) for (let i = 0; i < m.idx.length; i++) expect(at(out, n++)).toEqual(at(m, i));
  expect(n).toBe(out.idx.length);
  // a triangle from a wall to a floor keeps its normals: on it lies the limit for the holes
  const bend = { pos: Float32Array.from([0, 0, 0, 1, 0, 0, 1, 1, 0]), nor: Float32Array.from([0.8, 0.6, 0, 0.6, 0.8, 0, 1, 0, 0]), cut: new Float32Array(6), idx: Uint32Array.from([0, 1, 2]) };
  const kept = corners([box(0, 1500), bend]);
  expect([...kept.nor.slice(-9)]).toEqual([...bend.nor]);
});
