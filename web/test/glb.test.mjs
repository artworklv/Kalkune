import { expect, test } from 'bun:test';
import { MeshoptEncoder } from 'meshoptimizer';
import { flattenGlb } from '../src/flattenGlb.js';
import { unpackGlb } from '../src/unpackGlb.js';

function glb(doc, bin) {
  const json = new TextEncoder().encode(JSON.stringify(doc)), n = (json.length + 3) & ~3, m = (bin.length + 3) & ~3;
  const out = new Uint8Array(28 + n + m), v = new DataView(out.buffer);
  [0x46546c67, 2, out.length, n, 0x4e4f534a].forEach((x, i) => v.setUint32(4 * i, x, true));
  out.fill(0x20, 20, 20 + n);
  out.set(json, 20);
  v.setUint32(20 + n, m, true);
  v.setUint32(24 + n, 0x004e4942, true);
  out.set(bin, 28 + n);
  return out.buffer;
}
function read(buf) {
  const n = new DataView(buf).getUint32(12, true);
  return { doc: JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 20, n))), bin: 28 + n };
}

// a square: compressed positions and 16-bit indices, plain normalized 8-bit colours with a stride of 4
await MeshoptEncoder.ready;
const POS = new Float32Array([0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0]), IDX = new Uint16Array([0, 1, 2, 0, 2, 3]);
const pos = MeshoptEncoder.encodeGltfBuffer(new Uint8Array(POS.buffer), 4, 12, 'ATTRIBUTES');
const idx = MeshoptEncoder.encodeGltfBuffer(new Uint8Array(IDX.buffer), 6, 2, 'TRIANGLES');
const col = Uint8Array.from([255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 51, 51, 51, 255]);
const at = (pos.length + 3) & ~3, end = (at + idx.length + 3) & ~3;
const bin = new Uint8Array(end + col.length);
bin.set(pos); bin.set(idx, at); bin.set(col, end);
const packed = (byteOffset, byteLength, byteStride, count, mode) => ({ EXT_meshopt_compression: { buffer: 0, byteOffset, byteLength, byteStride, count, mode } });
const SQUARE = {
  asset: { version: '2.0' }, scenes: [{ nodes: [0] }], nodes: [{ mesh: 0 }],
  extensionsRequired: ['EXT_meshopt_compression'], extensionsUsed: ['EXT_meshopt_compression'],
  buffers: [{ byteLength: bin.length }, { byteLength: 60 }],
  bufferViews: [{ buffer: 1, byteLength: 48, byteStride: 12, extensions: packed(0, pos.length, 12, 4, 'ATTRIBUTES') },
    { buffer: 1, byteOffset: 48, byteLength: 12, extensions: packed(at, idx.length, 2, 6, 'TRIANGLES') }, { buffer: 0, byteOffset: end, byteLength: 16, byteStride: 4 }],
  accessors: [{ bufferView: 0, componentType: 5126, count: 4, type: 'VEC3' }, { bufferView: 1, componentType: 5123, count: 6, type: 'SCALAR' },
    { bufferView: 2, componentType: 5121, normalized: true, count: 4, type: 'VEC4' }],
  meshes: [{ primitives: [{ attributes: { POSITION: 0, COLOR_0: 2 }, indices: 1 }] }],
};

test('a compressed model becomes a plain glTF with the same numbers', async () => {
  const out = await unpackGlb(glb(SQUARE, bin)), { doc, bin: base } = read(out);
  expect(doc.extensionsRequired).toBeUndefined();
  expect(doc.buffers).toHaveLength(1);
  const [p, i] = doc.bufferViews;
  expect(new Float32Array(out, base + p.byteOffset, 12)).toEqual(POS);
  const tris = [...new Uint16Array(out, base + i.byteOffset, 6)];
  expect(new Set(tris)).toEqual(new Set([0, 1, 2, 3]));
});

test('a flat model has float32 and uint32 runs, and turned triangles', async () => {
  const out = await flattenGlb(glb(SQUARE, bin)), { doc, bin: base } = read(out);
  const [p, i, c] = [doc.runs[0], doc.runs[1], doc.runs[2]];
  const v = new Float32Array(out, base + p[0], 12), t = new Uint32Array(out, base + i[0], 6);
  expect(v).toEqual(POS);
  const colours = new Float32Array(out, base + c[0], 16);
  expect(colours[0]).toBe(1);
  expect(colours[12]).toBeCloseTo(0.2, 5);
  for (let k = 0; k < 6; k += 3) {        // seen from +z the glTF triangle goes counterclockwise, this one clockwise
    const [a, b, d] = [t[k], t[k + 1], t[k + 2]].map((n) => [v[3 * n], v[3 * n + 1]]);
    expect((b[0] - a[0]) * (d[1] - a[1]) - (b[1] - a[1]) * (d[0] - a[0])).toBeLessThan(0);
  }
});

test('an sRGB texture is marked as linear, a linear one stays, and nothing else changes', async () => {
  const image = (transfer) => {      // the head of a KTX2 file: the offset of its descriptor at byte 48, the transfer function in it
    const b = new Uint8Array(140).map((_, i) => i);
    new DataView(b.buffer).setUint32(48, 104, true);
    b[104 + 14] = transfer;
    return b;
  };
  const doc = { asset: { version: '2.0' }, buffers: [{ byteLength: 280 }], bufferViews: [0, 140].map((byteOffset) => ({ buffer: 0, byteOffset, byteLength: 140 })),
    images: [0, 1].map((bufferView) => ({ bufferView, mimeType: 'image/ktx2' })) };
  const both = new Uint8Array(280);
  both.set(image(2));
  both.set(image(1), 140);
  for (const extra of [{}, { extensionsRequired: ['KHR_mesh_quantization'] }]) {
    const out = await unpackGlb(glb({ ...doc, ...extra }, both)), { doc: after, bin: base } = read(out);
    for (const i of [0, 1]) expect(new Uint8Array(out, base + after.bufferViews[i].byteOffset, 140)).toEqual(image(1));
  }
});

test('a file that is no GLB is a fault', async () => {
  expect(unpackGlb(new TextEncoder().encode('<html>404 of the host</html>').buffer)).rejects.toThrow('not a GLB');
});
