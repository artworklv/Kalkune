import { expect, test } from 'bun:test';
import { read } from 'ktx-parse';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { CAPS, small } from '../../tools/textures.mjs';
import { flattenGlb } from '../src/flattenGlb.js';

const DIR = join(import.meta.dir, '../../models'), load = (n) => readFileSync(join(DIR, n)), buf = (b) => b.buffer.slice(b.byteOffset, b.byteOffset + b.length);
const open = (b) => { const end = 20 + b.readUInt32LE(12); return { doc: JSON.parse(b.toString('utf8', 20, end)), bin: b.subarray(end + 8) }; };
const images = (b) => { const { doc, bin } = open(b); return doc.images.map((i) => { const v = doc.bufferViews[i.bufferView]; return read(bin.subarray(v.byteOffset, v.byteOffset + v.byteLength)); }); };

test('a model with small textures has the same shape, and each picture is a mip level of the old one', async () => {
  if (!existsSync(DIR)) return;
  for (const name of ['kvartal.glb', 'attachments.glb', 'lights.glb', 'town_parts.glb']) {
    const old = load(name), now = small(old, CAPS[name]);
    const [a, b] = [open(Buffer.from(await flattenGlb(buf(old)))), open(Buffer.from(await flattenGlb(buf(now))))];
    expect(b.doc.meshes).toEqual(a.doc.meshes);
    // the vertices and the indices, unpacked: they come before the pictures
    expect(b.doc.runs).toEqual(a.doc.runs);
    const end = Math.min(...a.doc.images.map((i) => i.run[0]));
    expect(end).toBeGreaterThan(1000);
    expect(Buffer.compare(a.bin.subarray(0, end), b.bin.subarray(0, end))).toBe(0);
    const was = images(old), { doc } = open(old), trees = new Set(doc.materials.filter((m) => m.name === 'k16_treeline' || m.name === 'k16_pond_willow').flatMap((m) => [m.pbrMetallicRoughness?.baseColorTexture, m.normalTexture, m.pbrMetallicRoughness?.metallicRoughnessTexture]).filter(Boolean).map((t) => doc.textures[t.index].extensions.KHR_texture_basisu.source));
    images(now).forEach((k, i) => {
      const o = was[i], skip = o.levels.length - k.levels.length;
      if (trees.has(i)) expect(skip).toBe(0);
      else expect(Math.max(k.pixelWidth, k.pixelHeight)).toBeLessThanOrEqual(CAPS[name]);
      expect([k.pixelWidth, k.pixelHeight]).toEqual([o.pixelWidth >> skip, o.pixelHeight >> skip]);
      expect(Buffer.compare(k.levels[0].levelData, o.levels[skip].levelData)).toBe(0);
    });
  }
}, 60000);

test('the leaves of the willow keep their size and their smooth filter, the walls get texels', () => {
  if (!existsSync(DIR)) return;
  const old = load('k16.glb'), now = small(old, 256), { doc } = open(now), before = images(old), after = images(now), size = (l, m) => { const s = doc.textures[m.pbrMetallicRoughness.baseColorTexture.index]; return [l[s.extensions.KHR_texture_basisu.source].pixelWidth, doc.samplers[s.sampler].magFilter]; };
  const find = (n) => doc.materials.find((m) => m.name === n);
  expect(size(after, find('k16_pond_willow'))).toEqual([size(before, find('k16_pond_willow'))[0], 9729]);
  expect(size(after, find('k16_stairpaint'))).toEqual([256, 9728]);
}, 60000);
