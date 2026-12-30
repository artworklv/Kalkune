// A GLB for the mesh builder of the game (game/core/glb.gd): each accessor of a mesh is a tight run of float32 or uint32,
// so that Godot turns it into a packed array with one native call. GLTFDocument needs 169 s for k16.glb.
// The triangles are turned (glTF: front faces counterclockwise, Godot: clockwise); their numbers stay.
import { picture } from './basis.js';
import { unpackGlb } from './unpackGlb.js';

const SIZE = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 };
const READ = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const SCALE = { 5120: 127, 5121: 255, 5122: 32767, 5123: 65535 };

/** @returns {Promise<ArrayBuffer>} a GLB; `doc.runs[accessor]` = [first byte in the BIN chunk, number of elements] */
export async function flattenGlb(data) {
  const src = await unpackGlb(data);
  const jsonSize = new DataView(src).getUint32(12, true), bin = 28 + jsonSize;
  const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(src, 20, jsonSize)));
  const indices = new Set(doc.meshes.flatMap((m) => m.primitives.map((p) => p.indices)));
  const used = new Set(doc.meshes.flatMap((m) => m.primitives.flatMap((p) => [p.indices, ...Object.values(p.attributes)])));
  const runs = {}, parts = [];
  let size = 0;
  for (const i of used) {
    const a = doc.accessors[i], v = doc.bufferViews[a.bufferView], T = READ[a.componentType], n = SIZE[a.type];
    const step = v.byteStride ? v.byteStride / T.BYTES_PER_ELEMENT : n;
    const first = bin + v.byteOffset + (a.byteOffset ?? 0), length = step * (a.count - 1) + n;
    const from = first % T.BYTES_PER_ELEMENT ? new T(src.slice(first, first + length * T.BYTES_PER_ELEMENT)) : new T(src, first, length);
    let to;
    if (indices.has(i)) {
      to = new Uint32Array(from);
      for (let k = 0; k < to.length; k += 3) { const b = to[k + 1]; to[k + 1] = to[k + 2]; to[k + 2] = b; }
    } else if (T === Float32Array && step === n) to = from;
    else {
      const scale = a.normalized ? 1 / SCALE[a.componentType] : 1, low = a.normalized ? -1 : -Infinity;
      to = new Float32Array(a.count * n);
      for (let e = 0; e < a.count; e++) for (let c = 0; c < n; c++) to[e * n + c] = Math.max(low, from[e * step + c] * scale);
    }
    runs[i] = [size, a.count];
    parts.push([size, new Uint8Array(to.buffer, to.byteOffset, to.byteLength)]);
    size += to.byteLength;
  }
  for (const image of doc.images ?? []) {
    const v = doc.bufferViews[image.bufferView], { bytes, raw } = picture(new Uint8Array(src, bin + v.byteOffset, v.byteLength));
    image.run = [size, bytes.length];
    if (raw) image.raw = raw;
    parts.push([size, bytes]);
    size = (size + bytes.length + 3) & ~3;
  }
  doc.runs = runs;
  delete doc.accessors;
  delete doc.bufferViews;
  const json = new TextEncoder().encode(JSON.stringify(doc)), jsonLength = (json.length + 3) & ~3;
  const out = new ArrayBuffer(28 + jsonLength + size), bytes = new Uint8Array(out);
  new Uint32Array(out, 0, 5).set([0x46546c67, 2, out.byteLength, jsonLength, 0x4e4f534a]);
  bytes.fill(0x20, 20, 20 + jsonLength);
  bytes.set(json, 20);
  new Uint32Array(out, 20 + jsonLength, 2).set([size, 0x004e4942]);
  for (const [at, part] of parts) bytes.set(part, 28 + jsonLength + at);
  return out;
}
