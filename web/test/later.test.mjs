import { expect, test } from 'bun:test';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { read } from 'ktx-parse';
import { part, topless } from '../../tools/later.mjs';
import { tight } from '../../tools/geometry.mjs';
import { flattenGlb } from '../src/flattenGlb.js';
import { sharp } from '../src/sharp.js';

const DIR = join(import.meta.dir, '../../models'), buf = (b) => b.buffer.slice(b.byteOffset, b.byteOffset + b.length);
const open = (b) => { const f = Buffer.from(b), end = 20 + f.readUInt32LE(12); return { doc: JSON.parse(f.toString('utf8', 20, end)), bin: f.subarray(end + 8) }; };

test('the page puts the pictures of the trees together again, level by level', () => {
  if (!existsSync(join(DIR, 'trees.glb'))) return;
  const old = readFileSync(join(DIR, 'trees.glb')), [small, tops] = topless(old), { doc, bin } = open(old);
  expect(small.length).toBeLessThan(0.35 * old.length);
  expect(small.length + tops.length).toBeLessThan(old.length + 5000);      // no byte two times
  const out = Buffer.from(sharp(buf(small), buf(tops))), size = out.readUInt32LE(0), base = (4 + size + 3) & ~3, { images } = JSON.parse(out.toString('utf8', 4, 4 + size));
  expect(images.map((i) => i.image)).toEqual(doc.images.map((_, i) => i));
  for (const { image, run: [at, length] } of images) {
    const v = doc.bufferViews[doc.images[image].bufferView], a = read(bin.subarray(v.byteOffset ?? 0, (v.byteOffset ?? 0) + v.byteLength)), b = read(out.subarray(base + at, base + at + length));
    expect([b.pixelWidth, b.pixelHeight, b.levelCount, b.vkFormat, b.supercompressionScheme]).toEqual([a.pixelWidth, a.pixelHeight, a.levelCount, a.vkFormat, a.supercompressionScheme]);
    expect(b.globalData).toEqual(a.globalData);
    a.levels.forEach((l, k) => { expect(Buffer.compare(l.levelData, b.levels[k].levelData)).toBe(0); expect(b.levels[k].uncompressedByteLength).toBe(l.uncompressedByteLength); });
  }
});

test('the two parts of the guns have each gun one time, with the same vertices', async () => {
  if (!existsSync(join(DIR, 'weapons.glb'))) return;
  const old = tight(readFileSync(join(DIR, 'weapons.glb'))), whole = open(await flattenGlb(buf(old))), free = (n) => /ak74m|svd/.test(n), seen = [];
  const roots = ({ doc }) => doc.scenes[doc.scene ?? 0].nodes.map((i) => doc.nodes[i]);
  // all numbers and pictures below a node, in the order of the file
  const below = ({ doc, bin }, n) => [n.name, n.translation, n.rotation, n.scale, n.extras, n.mesh === undefined ? null : doc.meshes[n.mesh].primitives.map((p) => {
    const run = (a) => { const [at, count] = doc.runs[a]; return Bun.hash(bin.subarray(at, at + count * { POSITION: 12, NORMAL: 12, TEXCOORD_0: 8 }[Object.keys(p.attributes).find((k) => p.attributes[k] === a)] || at + count * 4)); };
    const m = JSON.parse(JSON.stringify(doc.materials[p.material], (k, v) => (/Texture$/.test(k) ? Bun.hash(bin.subarray(...((r) => [r[0], r[0] + r[1]])(doc.images[doc.textures[v.index].extensions.KHR_texture_basisu.source].run))).toString() : v)));
    return [m, ...Object.entries(p.attributes).map(([k, a]) => [k, run(a).toString()]), run(p.indices).toString()];
  }), (n.children ?? []).map((c) => below({ doc, bin }, doc.nodes[c]))];
  const want = new Map(roots(whole).map((n) => [n.name, below(whole, n)]));
  for (const wants of [free, (n) => !free(n)]) {
    const one = open(await flattenGlb(buf(part(old, wants))));
    for (const n of roots(one)) { seen.push(n.name); expect(below(one, n)).toEqual(want.get(n.name)); }
  }
  expect(seen.sort()).toEqual([...want.keys()].sort());
}, 60000);
