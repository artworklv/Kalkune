#!/usr/bin/env bun
// Divides two models of the web build, so that the first picture waits for less (game/core/files.gd, `turn`). No byte is loaded two times.
//   trees.glb     keeps its pictures without the largest level; trees_top.bin has these levels, and the page puts them together (web/src/sharp.js)
//   weapons.glb   keeps the guns that each player has; weapons_more.glb has the others: only the server can give them
//   later.mjs <directory of the models in the build>
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { read } from '../web/node_modules/ktx-parse';
import { MeshoptDecoder, MeshoptEncoder } from '../web/node_modules/meshoptimizer/index.js';
import { assemble, tight } from './geometry.mjs';
import { cut } from './textures.mjs';

await MeshoptEncoder.ready;
await MeshoptDecoder.ready;

const FREE = /^w_(ak74m|svd)$/;
const open = (file) => { const end = 20 + file.readUInt32LE(12); return { json: JSON.parse(file.toString('utf8', 20, end)), bin: file.subarray(end + 8) }; };

/** `file` with pictures of half the size, and the levels that went: a JSON [[image, bytes, bytes unpacked, the row of the level for Basis], …] behind its size, then their bytes. */
export function topless(file) {
  const { json, bin } = open(file), rows = [], tops = [], fresh = new Map();
  json.images.forEach(({ bufferView, mimeType }, i) => {
    const { byteOffset = 0, byteLength } = json.bufferViews[bufferView], data = bin.subarray(byteOffset, byteOffset + byteLength);
    if (mimeType !== 'image/ktx2') return;
    const { levels: [top, ...rest], globalData, pixelWidth, pixelHeight } = read(data);
    if (!rest.length) return;
    fresh.set(bufferView, Buffer.from(cut(data, Math.max(pixelWidth, pixelHeight) / 2)));
    rows.push([i, top.levelData.length, top.uncompressedByteLength, globalData?.imageDescs[0] ?? null]);
    tops.push(top.levelData);
  });
  const text = Buffer.from(JSON.stringify(rows)), size = Buffer.alloc(4);
  size.writeUInt32LE(text.length);
  return [assemble(json, bin, fresh), Buffer.concat([size, text, ...tops])];
}

/** The part of `file` with the roots that `wants(name)`. The numbers of its vertices are the same. */
export function part(file, wants) {
  const { json, bin } = open(file), scene = json.scenes[json.scene ?? 0], views = [], out = { ...json, nodes: [], meshes: [], accessors: [], bufferViews: views, materials: [], textures: [], images: [], samplers: json.samplers };
  const once = (make) => { const seen = new Map(); return (i) => { if (!seen.has(i)) seen.set(i, make(i)); return seen.get(i); }; };
  const raw = once((v) => {
    const { count, byteStride, byteOffset = 0, byteLength, mode, filter } = json.bufferViews[v].extensions.EXT_meshopt_compression, to = new Uint8Array(count * byteStride);
    MeshoptDecoder.decodeGltfBuffer(to, count, byteStride, bin.subarray(byteOffset, byteOffset + byteLength), mode, filter);
    return to;
  });
  const WIDE = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 }, BYTES = { 5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4 }, joined = new Map(), fresh = new Map();
  const accessor = once((i) => {
    const a = { ...json.accessors[i] }, v = json.bufferViews[a.bufferView], ext = v.extensions.EXT_meshopt_compression, tightly = WIDE[a.type] * BYTES[a.componentType], step = v.byteStride ?? tightly, from = a.byteOffset ?? 0;
    if (!joined.has(a.bufferView)) { joined.set(a.bufferView, { at: views.length, parts: [], size: 0, stride: ext.byteStride, mode: ext.mode }); views.push({ ...v }); }
    const j = joined.get(a.bufferView), bytes = Math.ceil(((a.count - 1) * step + tightly) / j.stride) * j.stride;
    if (from % j.stride && ext.mode === 'ATTRIBUTES') throw new Error('later: an accessor that begins inside of a vertex');
    j.parts.push(raw(a.bufferView).subarray(from, from + bytes));
    a.byteOffset = j.size;
    a.bufferView = j.at;
    j.size += bytes;
    return out.accessors.push(a) - 1;
  });
  const image = once((i) => { const v = json.bufferViews[json.images[i].bufferView], at = v.byteOffset ?? 0; fresh.set(views.length, bin.subarray(at, at + v.byteLength)); return out.images.push({ ...json.images[i], bufferView: views.push({ ...v }) - 1 }) - 1; });
  const texture = once((i) => { const t = structuredClone(json.textures[i]), basis = t.extensions?.KHR_texture_basisu; if (basis) basis.source = image(basis.source); else t.source = image(t.source); return out.textures.push(t) - 1; });
  const material = once((i) => {
    const m = structuredClone(json.materials[i]), walk = (o) => { for (const [k, v] of Object.entries(o)) if (v && typeof v === 'object') { if (/Texture$/.test(k) && v.index !== undefined) v.index = texture(v.index); else walk(v); } };
    walk(m);
    return out.materials.push(m) - 1;
  });
  const mesh = once((i) => out.meshes.push({ ...json.meshes[i], primitives: json.meshes[i].primitives.map((p) => ({ ...p, ...(p.indices !== undefined && { indices: accessor(p.indices) }), ...(p.material !== undefined && { material: material(p.material) }),
    attributes: Object.fromEntries(Object.entries(p.attributes).map(([k, a]) => [k, accessor(a)])) })) }) - 1);
  const node = once((i) => { const n = { ...json.nodes[i] }, at = out.nodes.push(n) - 1; if (n.mesh !== undefined) n.mesh = mesh(n.mesh); if (n.children) n.children = n.children.map(node); return at; });
  const roots = scene.nodes.filter((i) => wants(json.nodes[i].name)).map(node);
  out.scenes = [{ ...scene, nodes: roots }];
  out.scene = 0;
  for (const { at, parts, size, stride, mode } of joined.values()) {
    const all = Buffer.concat(parts), v = views[at];
    v.byteLength = size;
    v.byteOffset = 0;
    v.extensions = { EXT_meshopt_compression: { buffer: 0, byteOffset: 0, byteStride: stride, count: size / stride, mode } };
    fresh.set(at, Buffer.from(MeshoptEncoder.encodeGltfBuffer(all, size / stride, stride, mode)));
    v.extensions.EXT_meshopt_compression.byteLength = fresh.get(at).length;
  }
  return tight(assemble(out, bin, fresh));
}

if (import.meta.main) {
  const dir = process.argv[2], file = (n) => readFileSync(join(dir, n)), put = (n, data) => { writeFileSync(join(dir, n), data); return `${n} ${(data.length / 1e6).toFixed(1)} MB`; };
  const [trees, tops] = topless(file('trees.glb')), guns = file('weapons.glb');
  console.log('later:', put('trees.glb', trees), put('trees_top.bin', tops), put('weapons_more.glb', part(guns, (n) => !FREE.test(n))), put('weapons.glb', part(guns, (n) => FREE.test(n))));
}
