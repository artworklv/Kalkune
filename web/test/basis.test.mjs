import { expect, test } from 'bun:test';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { read } from 'ktx-parse';
import { picture, prepare } from '../src/basis.js';

const ROOT = join(import.meta.dir, '../..'), WASM = join(ROOT, 'web/vendor/basis/basis_transcoder.wasm'), BPTC = 22, DXT5 = 19;
const pictures = (name) => { const f = readFileSync(join(ROOT, 'models', name)), end = 20 + f.readUInt32LE(12), doc = JSON.parse(f.toString('utf8', 20, end)), bin = f.subarray(end + 8); return doc.images.map((i) => { const v = doc.bufferViews[i.bufferView]; return new Uint8Array(bin.subarray(v.byteOffset ?? 0, (v.byteOffset ?? 0) + v.byteLength)); }); };

test('each picture of a model gets the format of the card, with all mip levels', async () => {
  if (!existsSync(join(ROOT, 'models/turrets.glb'))) return;
  const all = ['turrets.glb', 'zombies_gore.glb', 'lights.glb'].flatMap(pictures);
  expect(picture(all[0])).toEqual({ bytes: all[0] });      // before `prepare` the engine reads the file
  await prepare({ rgb: [6, BPTC], rgba: [3, DXT5] }, async () => readFileSync(WASM));
  let clear = 0;
  for (const file of all) {
    const { pixelWidth: w, pixelHeight: h, levels } = read(file), { bytes, raw } = picture(file);
    // both formats have 16 bytes for 4 x 4 px
    const size = levels.reduce((sum, _, l) => sum + 16 * Math.ceil(Math.max(1, w >> l) / 4) * Math.ceil(Math.max(1, h >> l) / 4), 0);
    expect(raw).toEqual([raw[0], w, h, levels.length > 1 ? 1 : 0]);
    expect([BPTC, DXT5]).toContain(raw[0]);
    expect(bytes.length).toBe(size);
    expect(bytes.some((b) => b)).toBe(true);
    clear += raw[0] === DXT5;
  }
  expect(clear).toBeLessThan(all.length);
});

test('a picture that is no KTX2, or without a format of the card, stays as it is', async () => {
  const png = Uint8Array.from([137, 80, 78, 71, 13, 10, 26, 10]);
  await prepare({ rgb: null, rgba: null }, async () => readFileSync(WASM));
  expect(picture(png)).toEqual({ bytes: png });
  if (existsSync(join(ROOT, 'models/turrets.glb'))) { const [file] = pictures('turrets.glb'); expect(picture(file)).toEqual({ bytes: file }); }
});
