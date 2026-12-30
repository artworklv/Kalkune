// The positions, normals and texture coordinates of the models in fewer bytes. The files have them as whole 32-bit floats: k16.glb had 28 MB of
// them, half of it digits below a hair. Here a number goes to the nearest step of a fine grid, and Meshopt packs it with its filter EXPONENTIAL.
// The reader still gets 32-bit floats: the page, the game and the tests need no change, and an open page of an older release can read the file.
import { createHash } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import { MeshoptDecoder, MeshoptEncoder } from '../web/node_modules/meshoptimizer/index.js';
import { read } from '../web/node_modules/ktx-parse';

await MeshoptEncoder.ready;
await MeshoptDecoder.ready;

/** The largest error of a number: half of a step. */
export const WORLD = 2 ** -13;       // m, 0.12 mm: a yard, a house
export const HAND = 2 ** -17;        // m, 0.008 mm: a gun, a face, all that is smaller than SMALL
export const SMALL = 10;             // m
export const NORMAL = 2 ** -12;      // 0.014 degrees for each axis
export const TEXEL = 2 ** -5;        // of a texel of the largest texture of the file
const BITS = 24;                     // of the filter

/** The views of the streams with 32-bit floats: view -> 'pos', 'nor' or 'uv'. A view with another kind of numbers stays as it is. */
function streams(json) {
  const kinds = new Map(), put = (accessor, kind) => {
    const { bufferView: v, componentType } = json.accessors[accessor], ok = componentType === 5126 ? kind : 'other';
    if (v !== undefined) kinds.set(v, kinds.has(v) && kinds.get(v) !== ok ? 'other' : ok);
  };
  const KIND = { POSITION: 'pos', NORMAL: 'nor', TEXCOORD_0: 'uv' };
  for (const { primitives } of json.meshes ?? []) for (const p of primitives) {
    for (const [name, a] of Object.entries(p.attributes)) put(a, KIND[name] ?? 'other');
    for (const t of p.targets ?? []) for (const a of Object.values(t)) put(a, 'other');
    if (p.indices !== undefined) put(p.indices, 'other');
  }
  return kinds;
}

/** A GLB of `json` and the views of `bin`, each with its new bytes when `fresh` has some: view -> Buffer. The same bytes are in it once. */
export function assemble(json, bin, fresh) {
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
    const from = v.extensions?.EXT_meshopt_compression ?? v;
    if (from.buffer !== 0) return;
    const data = fresh.get(i) ?? bin.subarray(from.byteOffset ?? 0, (from.byteOffset ?? 0) + from.byteLength);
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

const packed = (data) => gzipSync(data, { level: 6 }).length;

/**
 * The model `file` (a GLB) with tight numbers. `seen` gets { view, kind, worst, before, after } for each stream that changed: the largest error
 * and the bytes with gzip. The same Buffer when nothing gets smaller.
 */
export function tight(file, seen = []) {
  const end = 20 + file.readUInt32LE(12), json = JSON.parse(file.toString('utf8', 20, end)), bin = file.subarray(end + 8), fresh = new Map();
  let size = 256;
  for (const { bufferView: v, mimeType } of json.images ?? []) {
    if (v === undefined || mimeType !== 'image/ktx2') continue;
    const { byteOffset = 0, byteLength } = json.bufferViews[v], { pixelWidth, pixelHeight } = read(bin.subarray(byteOffset, byteOffset + byteLength));
    size = Math.max(size, pixelWidth, pixelHeight);
  }
  for (const [v, kind] of streams(json)) {
    const ext = json.bufferViews[v].extensions?.EXT_meshopt_compression;
    if (kind === 'other' || !ext || ext.mode !== 'ATTRIBUTES' || ext.filter && ext.filter !== 'NONE') continue;
    const { count, byteStride: stride } = ext, was = bin.subarray(ext.byteOffset ?? 0, (ext.byteOffset ?? 0) + ext.byteLength), old = new Float32Array(count * stride / 4);
    MeshoptDecoder.decodeGltfBuffer(new Uint8Array(old.buffer), count, stride, was, ext.mode);
    const max = old.reduce((m, x) => Math.max(m, Math.abs(x)), 0), error = kind === 'nor' ? NORMAL : kind === 'uv' ? TEXEL / size : max < SMALL ? HAND : WORLD;
    const bits = Math.min(BITS, Math.max(0, Math.floor(Math.log2(max)) + 1) + Math.ceil(-Math.log2(error)));      // the filter has no smaller unit than 1
    const now = MeshoptEncoder.encodeGltfBuffer(MeshoptEncoder.encodeFilterExp(old, count, stride, bits, 'SharedComponent'), count, stride, 'ATTRIBUTES');
    const [before, after] = [packed(was), packed(now)];
    if (after > 0.95 * before) continue;
    const back = new Float32Array(old.length);
    MeshoptDecoder.decodeGltfBuffer(new Uint8Array(back.buffer), count, stride, now, 'ATTRIBUTES', 'EXPONENTIAL');
    const worst = back.reduce((m, x, i) => Math.max(m, Math.abs(x - old[i])), 0);
    if (bits < BITS && worst > error * 1.01) throw new Error(`geometry: an error of ${worst} with ${bits} bits for ${kind} up to ${max}, ${error} is the limit`);
    if (worst > error * 1.01) continue;      // a town of 9 km has no such step in 24 bits
    seen.push({ view: v, kind, worst, size, before, after });
    fresh.set(v, Buffer.from(now));
    ext.filter = 'EXPONENTIAL';
  }
  return fresh.size ? assemble(json, bin, fresh) : file;
}
