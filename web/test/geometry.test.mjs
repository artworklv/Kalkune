import { expect, test } from 'bun:test';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { HAND, NORMAL, TEXEL, WORLD, tight } from '../../tools/geometry.mjs';
import { unpackGlb } from '../src/unpackGlb.js';

const DIR = join(import.meta.dir, '../../models'), buf = (b) => b.buffer.slice(b.byteOffset, b.byteOffset + b.length);
const open = (b) => { const f = Buffer.from(b), end = 20 + f.readUInt32LE(12); return { doc: JSON.parse(f.toString('utf8', 20, end)), bin: f.subarray(end + 8) }; };

// the page reads the file with the code that it had before: that is what counts
test('a tight model is the same model for the page, to less than a hair', async () => {
  if (!existsSync(join(DIR, 'kvartal.glb'))) return;
  for (const [name, far] of [['kvartal.glb', WORLD], ['turrets.glb', HAND]]) {
    const old = readFileSync(join(DIR, name)), seen = [], now = tight(old, seen), [a, b] = [open(await unpackGlb(buf(old))), open(await unpackGlb(buf(now)))];
    expect(now.length).toBeLessThan(0.85 * old.length);
    expect(b.doc.accessors).toEqual(a.doc.accessors);
    expect(b.doc.meshes).toEqual(a.doc.meshes);
    const kind = new Map(seen.map((s) => [s.view, s])), limit = (s) => ({ pos: far, nor: NORMAL, uv: TEXEL / s.size })[s.kind];
    a.doc.bufferViews.forEach((v, i) => {
      const w = b.doc.bufferViews[i], [x, y] = [a.bin.subarray(v.byteOffset, v.byteOffset + v.byteLength), b.bin.subarray(w.byteOffset, w.byteOffset + w.byteLength)], s = kind.get(i);
      if (!s) return expect(Buffer.compare(x, y)).toBe(0);      // indices, pictures, all other numbers
      let worst = 0;
      for (let k = 0; k < x.length; k += 4) worst = Math.max(worst, Math.abs(x.readFloatLE(k) - y.readFloatLE(k)));
      expect(worst).toBeGreaterThan(0);
      expect(worst).toBeLessThanOrEqual(1.01 * limit(s));
    });
  }
}, 60000);
