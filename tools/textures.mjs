#!/usr/bin/env bun
// Owner requirement 80: small textures whose texels show near the eye, as on the carpets (decision 97 of the old game, its
// web/sharedTextures.js). The release `models` keeps the full textures; here the models get copies without the mip levels above CAPS and
// with the filter NEAREST near the eye. A mip level is the picture that the maker of the model made for this size, nothing is computed
// anew. The first visit had 263 MB before.
//   textures.mjs [directory]     writes the models of CAPS there; without it to build/models, for the editor and the tests
import { read, write } from '../web/node_modules/ktx-parse';
import { existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), DIR = join(ROOT, 'models'), OUT = join(ROOT, 'build/models');
/** The largest side of a texture in px. trees.glb, the zombies and the BTR are as their makers made them, as in the old game. */
export const CAPS = {
  'k16.glb': 256, 'kvartal.glb': 256, 'chars_m.glb': 256, 'chars_f.glb': 256, 'lights.glb': 256, 'town_parts.glb': 256, 'detail_parts.glb': 256,
  'weapons.glb': 512, 'arsenal.glb': 512, 'attachments.glb': 512, 'c4.glb': 512, 'sacks.glb': 512, 'turrets.glb': 1024, 'car.glb': 1024,
};
const SMOOTH = 'car.glb';                                // it keeps its look (requirement 74)
const LEAVES = /^k16_(pond_willow|treeline)$/;           // the trees too: these textures stay as they are
const NEAREST = 9728;

/** The KTX2 file `data` without the mip levels that are larger than `cap` px. */
export function cut(data, cap) {
  const c = read(data), size = Math.max(c.pixelWidth, c.pixelHeight);
  let k = 0;
  while (k < c.levels.length - 1 && size >> k > cap) k++;
  if (!k) return data;
  c.levels.splice(0, k);
  c.pixelWidth >>= k;
  c.pixelHeight >>= k;
  c.levelCount = c.levels.length;
  if (c.globalData) c.globalData.imageDescs = c.globalData.imageDescs.slice(k);
  return write(c, { keepWriter: true });
}

/** The model `file` (a GLB) with small textures; the same picture is in it once. */
export function small(file, cap, smooth = false) {
  const end = 20 + file.readUInt32LE(12), json = JSON.parse(file.toString('utf8', 20, end)), bin = file.subarray(end + 8);
  const trees = json.materials.filter((m) => LEAVES.test(m.name)).flatMap((m) => [m.pbrMetallicRoughness?.baseColorTexture, m.pbrMetallicRoughness?.metallicRoughnessTexture, m.normalTexture]).filter(Boolean).map((t) => json.textures[t.index]);
  const whole = new Set(trees.map((t) => t.extensions.KHR_texture_basisu.source));
  const images = new Map();      // the view of an image -> its new bytes
  json.images.forEach((image, i) => {
    if (image.bufferView === undefined) throw new Error('an image outside of the file');
    const v = json.bufferViews[image.bufferView], data = bin.subarray(v.byteOffset ?? 0, (v.byteOffset ?? 0) + v.byteLength);
    images.set(image.bufferView, image.mimeType !== 'image/ktx2' || whole.has(i) ? data : cut(data, cap));
  });
  if (!smooth) {
    // the trees get samplers of their own before the others change
    const own = trees.map((t) => json.samplers.push({ ...json.samplers[t.sampler] }) - 1);
    json.samplers.forEach((s, i) => { if (!own.includes(i)) s.magFilter = NEAREST; });
    trees.forEach((t, i) => { t.sampler = own[i]; });
  }
  // the parts of the file in their order: images, and the streams of Meshopt or the views without it
  const parts = [], known = new Map();
  let length = 0;
  const add = (data) => {
    const hash = createHash('sha256').update(data).digest('hex');
    if (known.has(hash)) return known.get(hash);
    const at = length;
    parts.push(data, Buffer.alloc(-data.length & 3));
    length += data.length + (-data.length & 3);
    known.set(hash, at);
    return at;
  };
  json.bufferViews.forEach((v, i) => {
    const packed = v.extensions?.EXT_meshopt_compression, from = packed ?? v;
    if (from.buffer !== 0) return;
    const data = images.get(i) ?? bin.subarray(from.byteOffset ?? 0, (from.byteOffset ?? 0) + from.byteLength);
    from.byteOffset = add(data);
    from.byteLength = data.length;
  });
  json.buffers[0].byteLength = length;
  const text = Buffer.from(JSON.stringify(json)), size = (text.length + 3) & ~3, head = Buffer.alloc(28 + size, 32);
  head.write('glTF');
  head.writeUInt32LE(2, 4);
  head.writeUInt32LE(head.length + length, 8);
  head.writeUInt32LE(size, 12);
  head.write('JSON', 16);
  text.copy(head, 20);
  head.writeUInt32LE(length, 20 + size);
  head.write('BIN\0', 24 + size);
  return Buffer.concat([head, ...parts]);
}

/** Writes what is not there or older than its source. */
export function smallModels(to = OUT) {
  mkdirSync(to, { recursive: true });
  const code = statSync(fileURLToPath(import.meta.url)).mtimeMs;
  let before = 0, after = 0;
  for (const [name, cap] of Object.entries(CAPS)) {
    const from = join(DIR, name), at = join(to, name);
    before += statSync(from).size;
    if (to !== OUT || !existsSync(at) || statSync(at).mtimeMs < Math.max(code, statSync(from).mtimeMs)) writeFileSync(at, small(readFileSync(from), cap, name === SMOOTH));
    after += statSync(at).size;
  }
  return `textures: ${Object.keys(CAPS).length} models, ${(before / 1e6).toFixed(0)} MB -> ${(after / 1e6).toFixed(0)} MB`;
}

if (import.meta.main) console.log(smallModels(process.argv[2]));
