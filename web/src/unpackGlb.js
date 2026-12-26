// A GLB of gltfpack (EXT_meshopt_compression) as a GLB that Godot reads: each compressed buffer view decoded, one buffer.
// The browser runs it in a worker (unpackWorker.js), the tools run it with Bun (tools/unpack.mjs).
import { MeshoptDecoder } from 'meshoptimizer';

const MAGIC = 0x46546c67, JSON_CHUNK = 0x4e4f534a, BIN_CHUNK = 0x004e4942;
const MESHOPT = ['EXT_meshopt_compression', 'KHR_meshopt_compression'];
// Godot's accessors read normalized integers, but its extension check does not know the name.
const DROPPED = new Set([...MESHOPT, 'KHR_mesh_quantization']);
const align = (n) => (n + 3) & ~3;

/**
 * Godot 4.7 (modules/ktx) makes a KTX2 texture with the transfer function sRGB 32 bits a texel and turns it into linear light with
 * 8 bits: 4 to 8 times the memory, seconds of work, and too dark, as the Compatibility renderer reads sRGB. Marked as linear
 * its texels stay as they are, in a compressed format of the GPU. Only the colour textures are sRGB: the normal, roughness and
 * metal maps are marked as linear in the files, they do not change.
 */
function keepSrgb(doc, bytes, first) {
  for (const { mimeType, bufferView } of doc.images ?? []) {
    if (mimeType !== 'image/ktx2') continue;
    const at = first + (doc.bufferViews[bufferView].byteOffset ?? 0), view = new DataView(bytes.buffer, bytes.byteOffset + at);
    const transfer = view.getUint32(48, true) + 14;      // the byte `transferFunction` of the data format descriptor
    if (view.getUint8(transfer) === 2) view.setUint8(transfer, 1);
  }
}

/** @param {ArrayBuffer} data its textures change in place @returns {Promise<ArrayBuffer>} the same buffer when no mesh is compressed */
export async function unpackGlb(data) {
  const head = new DataView(data);
  if (data.byteLength < 20 || head.getUint32(0, true) !== MAGIC) throw new Error('not a GLB');
  const jsonSize = head.getUint32(12, true);
  const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(data, 20, jsonSize)));
  if (!doc.extensionsRequired?.some((e) => DROPPED.has(e))) {
    keepSrgb(doc, new Uint8Array(data), 20 + jsonSize + 8);
    return data;
  }
  await MeshoptDecoder.ready;

  const bin = 20 + jsonSize + 8;
  let size = 0;
  const views = doc.bufferViews.map((v) => {
    const packed = MESHOPT.map((e) => v.extensions?.[e]).find(Boolean);
    const at = size;
    size = align(size + v.byteLength);
    return { v, packed, at, from: v.byteOffset ?? 0 };
  });

  for (const { v, packed, at } of views) {
    v.buffer = 0;
    v.byteOffset = at;
    if (packed) for (const e of MESHOPT) delete v.extensions[e];
    if (v.extensions && !Object.keys(v.extensions).length) delete v.extensions;
  }
  doc.buffers = [{ byteLength: size }];
  for (const k of ['extensionsRequired', 'extensionsUsed']) {
    doc[k] = doc[k]?.filter((e) => !DROPPED.has(e));
    if (!doc[k]?.length) delete doc[k];
  }
  const json = new TextEncoder().encode(JSON.stringify(doc));

  const jsonLength = align(json.length), total = 28 + jsonLength + size;
  const out = new ArrayBuffer(total), bytes = new Uint8Array(out), view = new DataView(out);
  view.setUint32(0, MAGIC, true);
  view.setUint32(4, 2, true);
  view.setUint32(8, total, true);
  view.setUint32(12, jsonLength, true);
  view.setUint32(16, JSON_CHUNK, true);
  bytes.fill(0x20, 20, 20 + jsonLength);
  bytes.set(json, 20);
  view.setUint32(20 + jsonLength, size, true);
  view.setUint32(24 + jsonLength, BIN_CHUNK, true);
  const base = 28 + jsonLength;
  for (const { v, packed, at, from } of views) {
    const target = bytes.subarray(base + at, base + at + v.byteLength);
    if (packed) {
      const source = new Uint8Array(data, bin + (packed.byteOffset ?? 0), packed.byteLength);
      MeshoptDecoder.decodeGltfBuffer(target, packed.count, packed.byteStride, source, packed.mode, packed.filter);
    } else target.set(new Uint8Array(data, bin + from, v.byteLength));
  }
  keepSrgb(doc, bytes, base);
  return out;
}
