// A body file (chars_m.glb with anims_m.glb) for game/players/bodies.gd: a GLB with the skeleton and the meshes for
// GLTFDocument, and the clips as ready key arrays. GLTFDocument copies the whole file for each accessor, and the clips
// have 4800 of them: without them it needs a quarter of the time, and nothing of the clips stops the page.
//
// The mask `_FEATURE_ID_0` of a vertex has a bit for each look that hides it (the skin under the clothes): its number, or `mask`
// of chars_meta.json for a look with the suit of another one. Each look
// gets its own mesh without these triangles, when it hides some, and only the vertices that are left.
import { MeshoptSimplifier } from 'meshoptimizer';
import { gridOf, uncovered } from './covers.js';
import { createPack } from './pack.js';
import { unpackGlb } from './unpackGlb.js';

const SIZE = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };
const READ = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const SCALE = { 5120: 127, 5121: 255, 5122: 32767, 5123: 65535 };
const FACE = ['body', 'eyes', 'eyebrows', 'eyelashes'];
const ARMS = ['fp_skin', 'fp_sleeve'], ARMS_BIT = 1 << 15;
const HAIR = /^(eye|short|ponytail|bob|long|braid|afro)/;
const SKIN = /^(body$|skin_)/, SOFT = /hair|eyebrow|eyelash|ponytail|bob0|short0|long0|braid|afro/i;      // no cover: the skin, cards of hair
// the largest error of the coarser levels as a part of the size of the mesh (CAPS of the old lod.js)
const CAPS = { body: [0.004, 0.012], hair: [0.008, 0.024] };
// The engine takes a level when its error (m) is less than a pixel. The error alone is too small: the skin at the hem of a skirt comes
// out through the cloth. With at least this much the levels come at about 8 m and 25 m, as in the old game (its STEPS).
const LEAST = [0.01, 0.034];

export function open(buf) {
  const n = new DataView(buf).getUint32(12, true), bin = 28 + n;
  const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 20, n)));
  return {
    doc,
    bytes(view) { const v = doc.bufferViews[view]; return new Uint8Array(buf, bin + (v.byteOffset ?? 0), v.byteLength); },
    /** The accessor `i` as float32 (or as it is, `raw`), without gaps. */
    read(i, raw = false) {
      const a = doc.accessors[i], v = doc.bufferViews[a.bufferView], T = READ[a.componentType], n = SIZE[a.type], size = T.BYTES_PER_ELEMENT;
      const step = v.byteStride ?? n * size, at = bin + (v.byteOffset ?? 0) + (a.byteOffset ?? 0), view = new DataView(buf);
      const get = { 5120: 'getInt8', 5121: 'getUint8', 5122: 'getInt16', 5123: 'getUint16', 5125: 'getUint32', 5126: 'getFloat32' }[a.componentType];
      const out = new (raw ? T : Float32Array)(a.count * n), k = a.normalized && !raw ? 1 / SCALE[a.componentType] : 1;
      for (let e = 0; e < a.count; e++) for (let c = 0; c < n; c++) {
        const x = view[get](at + e * step + c * size, true) * k;
        out[e * n + c] = k !== 1 ? Math.max(-1, x) : x;
      }
      return out;
    },
  };
}

/** The tangents of a mesh with a normal map: GLTFDocument would make them on the thread of the game. */
export function tangents(pos, nor, uv, idx) {
  const n = pos.length / 3, t = new Float32Array(3 * n), b = new Float32Array(3 * n), out = new Float32Array(4 * n);
  for (let i = 0; i < idx.length; i += 3) {
    const [p, q, r] = [idx[i], idx[i + 1], idx[i + 2]];
    const u1 = uv[2 * q] - uv[2 * p], v1 = uv[2 * q + 1] - uv[2 * p + 1], u2 = uv[2 * r] - uv[2 * p], v2 = uv[2 * r + 1] - uv[2 * p + 1];
    const det = u1 * v2 - u2 * v1;
    if (Math.abs(det) < 1e-14) continue;
    for (let c = 0; c < 3; c++) {
      const e1 = pos[3 * q + c] - pos[3 * p + c], e2 = pos[3 * r + c] - pos[3 * p + c];
      const s = (e1 * v2 - e2 * v1) / det, w = (e2 * u1 - e1 * u2) / det;
      for (const v of [p, q, r]) { t[3 * v + c] += s; b[3 * v + c] += w; }
    }
  }
  for (let v = 0; v < n; v++) {
    const [x, y, z] = [nor[3 * v], nor[3 * v + 1], nor[3 * v + 2]], d = x * t[3 * v] + y * t[3 * v + 1] + z * t[3 * v + 2];
    let a = [t[3 * v] - x * d, t[3 * v + 1] - y * d, t[3 * v + 2] - z * d], l = Math.hypot(...a);
    if (l < 1e-12) { a = Math.abs(x) < 0.9 ? [0, z, -y] : [-z, 0, x]; l = Math.hypot(...a) || 1; }
    a = a.map((c) => c / l);
    const cross = [y * a[2] - z * a[1], z * a[0] - x * a[2], x * a[1] - y * a[0]];
    // the bitangent of glTF points to −v
    out.set([...a, cross[0] * b[3 * v] + cross[1] * b[3 * v + 1] + cross[2] * b[3 * v + 2] < 0 ? -1 : 1], 4 * v);
  }
  return out;
}

const digest = async (bytes) => [...new Uint8Array(await crypto.subtle.digest('SHA-1', bytes))].map((b) => b.toString(16).padStart(2, '0')).join('');

function writeGlb(doc, parts, size) {
  doc.buffers = [{ byteLength: size }];
  const json = new TextEncoder().encode(JSON.stringify(doc)), length = (json.length + 3) & ~3;
  const out = new Uint8Array(28 + length + size), view = new DataView(out.buffer);
  [0x46546c67, 2, out.length, length, 0x4e4f534a].forEach((v, i) => view.setUint32(4 * i, v, true));
  out.fill(0x20, 20, 20 + length);
  out.set(json, 20);
  view.setUint32(20 + length, size, true);
  view.setUint32(24 + length, 0x004e4942, true);
  for (const [at, bytes] of parts) out.set(bytes, 28 + length + at);
  return out;
}

/**
 * @param {ArrayBuffer} data chars_<body>.glb @param {ArrayBuffer} more anims_<body>.glb @param {object} meta chars_meta.json
 * @param {string} body 'm' or 'f'
 * @returns {Promise<ArrayBuffer>} a pack: { glb: run, looks: {look: [node name]}, arms: {look: [node name]}, lods: {node: [[error, run]]},
 *   solid: {node: [faces, uv]}, images: [hash], clips: [{ name, length, tracks: [[bone, 'position' | 'rotation', run]] }] }
 */
export async function buildBody(data, more, meta, body) {
  await MeshoptSimplifier.ready;
  const src = open(await unpackGlb(data)), pack = createPack(), { doc } = src;
  const parts = [], views = [], accessors = [];
  let size = 0;
  const view = (bytes) => {
    views.push({ buffer: 0, byteOffset: size, byteLength: bytes.length });
    parts.push([size, bytes]);
    size = (size + bytes.length + 3) & ~3;
    return views.length - 1;
  };
  const accessor = (array, componentType, type, extra = {}) => {
    accessors.push({ bufferView: view(new Uint8Array(array.buffer, array.byteOffset, array.byteLength)), componentType, type, count: array.length / SIZE[type], ...extra });
    return accessors.length - 1;
  };

  // ---- the meshes of each look
  const nodes = doc.nodes.map((n) => ({ ...n })), meshes = [], lods = {}, looks = {}, arms = {}, solid = {}, made = new Map(), shapes = new Map();
  const skinned = doc.nodes.map((n, i) => [n, i]).filter(([n]) => n.mesh !== undefined && n.skin !== undefined);
  const root = doc.nodes.findIndex((n) => n.children?.some((c) => doc.nodes[c].name === 'body'));
  const holder = nodes[root];
  holder.children = holder.children.filter((c) => doc.nodes[c].mesh === undefined);
  const read = new Map();
  /** A primitive with the triangles that the mask `hide` leaves. */
  const part = (node, primitive, hide) => {
    const p = doc.meshes[node.mesh].primitives[primitive], base = primitive ? `${node.name}_${primitive}` : node.name;
    if (!read.has(p)) read.set(p, { idx: src.read(p.indices, true), mask: src.read(p.attributes._FEATURE_ID_0), rp: src.read(p.attributes.POSITION), rn: src.read(p.attributes.NORMAL) });
    const { idx, mask, rp, rn } = read.get(p), left = [];
    for (let i = 0; i < idx.length; i += 3) {
      if ((Math.round(mask[idx[i]]) | Math.round(mask[idx[i + 1]]) | Math.round(mask[idx[i + 2]])) & hide) continue;
      left.push(idx[i], idx[i + 1], idx[i + 2]);
    }
    const hair = HAIR.test(node.name), material = doc.materials[p.material];
    const layer = !hair && !(hide & ARMS_BIT) && node.name !== 'vest';      // the vest is on or off
    return { key: base, base, node, p, hide, hair, layer, rp, rn, whole: left.length === idx.length, index: Uint32Array.from(left),
      cover: layer && !SKIN.test(node.name) && !SOFT.test(material.name) && (material.alphaMode ?? 'OPAQUE') === 'OPAQUE' };
  };
  const add = ({ base, node, p, hide, hair, whole, index: left }, far) => {
    // a mesh that hides nothing is the same for all looks
    const name = whole && far.index === left ? base : `${base}__${hide & ~ARMS_BIT}${hide & ARMS_BIT ? 'a' : ''}`;
    if (made.has(name)) return name;
    made.set(name, true);
    if (!left.length) return null;
    const put = (primitive) => {
      meshes.push({ name, primitives: [{ ...primitive, material: p.material }] });
      holder.children.push(nodes.push({ name, mesh: meshes.length - 1, skin: node.skin }) - 1);
    };
    // a suit in another colour has the arrays of the first one
    const shape = p.attributes.POSITION + name.slice(base.length), first = shapes.get(shape);
    if (first) {
      put(first.primitive);
      lods[name] = lods[first.name];
      if (solid[first.name]) solid[name] = solid[first.name];
      return name;
    }
    const used = new Map(), order = [];
    const index = Uint32Array.from(left, (v) => { if (!used.has(v)) { used.set(v, order.length); order.push(v); } return used.get(v); });
    const pick = (a, n, raw) => { const all = src.read(a, raw), out = new all.constructor(order.length * n); order.forEach((v, i) => { for (let c = 0; c < n; c++) out[n * i + c] = all[n * v + c]; }); return out; };
    const at = p.attributes, pos = pick(at.POSITION, 3), nor = pick(at.NORMAL, 3), uv = pick(at.TEXCOORD_0, 2), joints = Uint8Array.from(pick(at.JOINTS_0, 4, true)), weights = pick(at.WEIGHTS_0, 4);
    const lo = [0, 1, 2].map((c) => pos.reduce((m, x, i) => (i % 3 === c ? Math.min(m, x) : m), Infinity)), hi = [0, 1, 2].map((c) => pos.reduce((m, x, i) => (i % 3 === c ? Math.max(m, x) : m), -Infinity));
    const attributes = {
      POSITION: accessor(pos, 5126, 'VEC3', { min: lo, max: hi }), NORMAL: accessor(nor, 5126, 'VEC3'), TEXCOORD_0: accessor(uv, 5126, 'VEC2'),
      JOINTS_0: accessor(joints, 5121, 'VEC4'), WEIGHTS_0: accessor(weights, 5126, 'VEC4'),
    };
    if (doc.materials[p.material].normalTexture) attributes.TANGENT = accessor(tangents(pos, nor, uv, index), 5126, 'VEC4');
    const primitive = { attributes, indices: accessor(index, 5125, 'SCALAR') };
    put(primitive);
    shapes.set(shape, { name, primitive });
    // the coarser levels: fewer triangles, a fixed edge (a gap between a sleeve and a hand shows)
    const extent = Math.max(...hi.map((h, c) => h - lo[c]));
    lods[name] = [];
    let last = index.length;
    // from what no cloth covers; the strip at the edge of a cover stays
    const from = far.index === left ? index : Uint32Array.from(far.index, (v) => used.get(v)), lock = far.lock && Uint8Array.from(order, (v) => far.lock[v]);
    for (const [n, cap] of CAPS[hair ? 'hair' : 'body'].entries()) {
      const flags = hair ? [] : ['LockBorder'];
      const [level, error] = lock ? MeshoptSimplifier.simplifyWithAttributes(from, pos, 3, new Float32Array(0), 0, [], lock, 0, cap, flags) : MeshoptSimplifier.simplify(from, pos, 3, 0, cap, flags);
      if (!level.length || level.length > 0.85 * last) continue;
      last = level.length;
      for (let i = 0; i < level.length; i += 3) [level[i + 1], level[i + 2]] = [level[i + 2], level[i + 1]];      // Godot: clockwise
      lods[name].push([Math.max(error * extent, LEAST[n]), pack.add(level)]);
    }
    // the place of a hit on the skin or the cloth: a coarser level is enough (wounds.gd)
    if (!hair && !(hide & ARMS_BIT)) {
      const level = lods[name].length ? MeshoptSimplifier.simplify(index, pos, 3, 0, CAPS.body[0], ['LockBorder'])[0] : index;
      const faces = new Float32Array(3 * level.length), at = new Float32Array(2 * level.length);
      level.forEach((v, i) => { faces.set(pos.subarray(3 * v, 3 * v + 3), 3 * i); at.set(uv.subarray(2 * v, 2 * v + 2), 2 * i); });
      solid[name] = [pack.add(faces), pack.add(at)];
    }
    return name;
  };
  meta.looks.forEach((look, i) => {
    if (look.body !== body) return;
    const bit = 1 << (look.mask ?? i);
    // an own look has a skin and eyes of its own
    const keep = new Set([...(look.own ? [] : FACE), ...look.meshes, 'vest']);
    const all = (names, hide) => {
      const order = [...names], list = skinned.filter(([n]) => names.has(n.name)).sort(([m], [n]) => order.indexOf(m.name) - order.indexOf(n.name)).flatMap(([n]) => doc.meshes[n.mesh].primitives.map((_, k) => part(n, k, hide)));
      const grids = list.filter((x) => x.cover).map((x) => ({ key: x.key, ...gridOf({ p: x.rp, index: x.index }) }));
      return list.map((x) => add(x, x.layer ? uncovered(x, grids) : { index: x.index, lock: null })).filter(Boolean);
    };
    looks[i] = all(keep, bit);
    arms[i] = all(new Set(ARMS), bit | ARMS_BIT);
  });
  // the vest that lies on a floor
  const item = nodes.find((n) => n.name === 'vest_item');
  if (item) {
    const primitives = doc.meshes[item.mesh].primitives.map((p) => {
      const idx = Uint32Array.from(src.read(p.indices, true)), pos = src.read(p.attributes.POSITION), nor = src.read(p.attributes.NORMAL), uv = src.read(p.attributes.TEXCOORD_0);
      return { material: p.material, indices: accessor(idx, 5125, 'SCALAR'), attributes: { POSITION: accessor(pos, 5126, 'VEC3'), NORMAL: accessor(nor, 5126, 'VEC3'), TEXCOORD_0: accessor(uv, 5126, 'VEC2'), TANGENT: accessor(tangents(pos, nor, uv, idx), 5126, 'VEC4') } };
    });
    meshes.push({ name: 'vest_item', primitives });
    item.mesh = meshes.length - 1;
  }
  const images = [], hashes = [];
  for (const image of doc.images) {
    const bytes = src.bytes(image.bufferView);
    images.push({ ...image, bufferView: view(bytes) });
    hashes.push(await digest(bytes));
  }
  const inverse = src.read(doc.skins[0].inverseBindMatrices);
  const skins = [{ ...doc.skins[0], inverseBindMatrices: accessor(inverse, 5126, 'MAT4') }];
  // the old mesh nodes stay in the list without a parent and without a mesh: the numbers of the bones do not change
  for (const [, i] of skinned) nodes[i] = { name: `_${i}` };
  const { extensionsUsed, extensionsRequired, samplers, textures, materials, scenes, asset } = doc;
  const glb = writeGlb({ asset, extensionsUsed, extensionsRequired, samplers, textures, materials, scenes, scene: 0, images, nodes, meshes, skins, accessors, bufferViews: views }, parts, size);

  // ---- the clips: the keys of Animation (`tracks/<n>/keys`): time, transition, value
  const clips = [], bones = new Set(skins[0].joints.map((j) => doc.nodes[j].name));
  for (const file of [src, open(await unpackGlb(more))]) {
    for (const a of file.doc.animations) {
      const tracks = [];
      let length = 0;
      for (const { sampler, target } of a.channels) {
        const bone = file.doc.nodes[target.node].name;
        if (target.path === 'scale' || !bones.has(bone)) continue;
        const s = a.samplers[sampler], times = file.read(s.input), values = file.read(s.output), n = values.length / times.length;
        length = Math.max(length, times.at(-1));
        let still = true;
        for (let i = n; still && i < values.length; i++) still = Math.abs(values[i] - values[i % n]) < 1e-6;
        const count = still ? 1 : times.length, keys = new Float32Array(count * (n + 2));
        for (let k = 0; k < count; k++) {
          keys.set([times[k], 1], k * (n + 2));
          keys.set(values.subarray(k * n, k * n + n), k * (n + 2) + 2);
        }
        tracks.push([bone, target.path === 'translation' ? 'position' : 'rotation', pack.add(keys)]);
      }
      clips.push({ name: a.name, length, tracks });
    }
  }
  return pack.finish({ glb: pack.add(glb), looks, arms, lods, solid, images: hashes, materials: materials.map((m) => m.name), clips });
}
