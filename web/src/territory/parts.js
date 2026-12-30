// The parts and the materials of the tiles (town_parts.glb, detail_parts.glb): the meshes of the fences, posts, signs and things of the yards, the
// leaves of the doors, and the textures. A part is one mesh for each shader.
import { picture } from '../basis.js';
import { breakLeaf } from '../destruction/leaf.js';
import { createPack } from '../pack.js';
import { layerOf, numberOf, OPAQUE } from './materials.js';
import { readTile } from './readTile.js';
import { packed, surfaces } from './surface.js';
import { GATE, partOf } from './thingKinds.js';
import { KEEP_BIT } from './tile.js';

const BASE = ['fence_panel', 'fence_pillar', 'sleeper', 'pole', 'sign', 'barrier'];

/** The triangles of leaf `k`: the 2 leaves of a gate are one mesh in the file, the middle parts them. */
function half(m, k) {
  const idx = m.idx, out = [];
  for (let t = 0; t < idx.length; t += 3) {
    const x = (m.pos[3 * idx[t]] + m.pos[3 * idx[t + 1]] + m.pos[3 * idx[t + 2]]) / 3;
    if (x < GATE / 2 === (k === 0)) out.push(idx[t], idx[t + 1], idx[t + 2]);
  }
  return { ...m, idx: Uint32Array.from(out) };
}

// The wooden leaves that the dead beat to pieces, and what their torn wood shows. The pieces of a style are the same in all houses.
const TORN = { inner: 'k16_dt_in_wood', padded: 'k16_dt_in_wood', board: 'k16_dt_ex_boards_v', panel: 'k16_dt_ex_boards_v' }, LEAF = [0.85, 2, 0.04];      // m of a usual one

/** The meshes of each piece of a leaf with the sides 0..1, −0.5..0.5 through it: [[mesh, …], …]. */
function piecesOf(meshes, raw) {
  const scaled = (list, by) => list.map((v, i) => v * by[i % 3]), back = LEAF.map((v) => 1 / v);
  const parts = meshes.map((m) => ({ name: m.material, pos: scaled(Array.from(m.pos), LEAF), nor: Array.from(m.nor), uv: m.uv, idx: m.idx })), out = [];
  for (const { name, pos, nor, uv, piece, idx } of breakLeaf(parts, { w: LEAF[0], h: LEAF[1], how: 'wood', seed: raw.length, raw })) {
    const at = scaled(pos, back), by = new Map();
    for (let t = 0; t < idx.length; t += 3) by.set(piece[idx[t]], [...(by.get(piece[idx[t]]) ?? []), idx[t], idx[t + 1], idx[t + 2]]);
    for (const [k, own] of by) (out[k] ??= []).push({ material: name, pos: new Float32Array(at), nor: new Float32Array(nor), uv: new Float32Array(uv), idx: Uint32Array.from(own) });
  }
  return out;
}

/** @param {{ town: string, detail: string, bases: Map }} msg */
export async function buildParts(msg, get) {
  const pack = createPack(), files = await Promise.all([get(msg.town), get(msg.detail)]), materials = [], images = [], parts = {};
  const custom = (m, v, out, at) => { out[at] = Math.max(0, numberOf(m.material)); out[at + 1] = KEEP_BIT; };
  const put = (name, meshes) => {
    const by = new Map();
    for (const m of meshes) {
      const own = layerOf(m.material), layer = own === 'cable' || own === 'ground' ? 'town' : own;
      if (!by.has(layer)) by.set(layer, []);
      by.get(layer).push(m);
    }
    parts[name] = [...by].flatMap(([layer, list]) => surfaces(list, custom, { pieces: false }).map((p) => packed(pack, layer, p)));
  };
  for (const buf of files) {
    const view = new DataView(buf), length = view.getUint32(12, true), doc = JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 20, length))), first = images.length;
    for (const { bufferView } of doc.images) {
      const v = doc.bufferViews[bufferView];
      const { bytes, raw } = picture(new Uint8Array(buf, 28 + length + (v.byteOffset ?? 0), v.byteLength));
      images.push({ type: 'image/ktx2', run: pack.add(bytes), raw });
    }
    const texture = (t) => (t ? first + (doc.textures[t.index].extensions?.KHR_texture_basisu ?? doc.textures[t.index]).source : -1);
    for (const m of doc.materials) {
      const p = m.pbrMetallicRoughness ?? {};
      if (materials.some((o) => o.name === m.name)) continue;
      materials.push({ name: m.name, number: numberOf(m.name), layer: layerOf(m.name), color: p.baseColorFactor ?? [1, 1, 1, 1], rough: p.roughnessFactor ?? 1, metal: p.metallicFactor ?? 1,
        map: texture(p.baseColorTexture), normal: texture(m.normalTexture), scale: m.normalTexture?.scale ?? 1, share: m.extras?.k16_share ?? '', tint: m.extras?.k16_tint ?? null, nr: !!m.extras?.k16_nr });
    }
    const groups = new Map();
    for (const m of (await readTile(buf)).meshes) {
      const name = m.path.find((n) => BASE.includes(n)) ?? /^(?:inst|leaf)_.*/.exec(m.path.find((n) => /^(inst|leaf)_/.test(n)) ?? '')?.[0];
      if (!name) continue;      // the quads of the materials
      const key = name.replace(/^inst_/, '');
      if (!groups.has(key)) groups.set(key, []);
      groups.get(key).push(m);
    }
    for (const [name, meshes] of groups) {
      const kind = partOf(name)?.kind, torn = TORN[name.replace('leaf_', '')];
      if (name.startsWith('leaf_') && torn) piecesOf(meshes, torn).forEach((list, k) => put(`piece_${name.slice(5)}_${k}`, list));
      if (kind === 'gate') { for (const k of [0, 1]) put(`${name}#${k}`, meshes.map((m) => half(m, k))); } else put(kind === 'wicket' ? `${name}#0` : name, meshes);
    }
  }
  let rooms = 0, panes = 0;
  for (const [r, p] of msg.bases.sizes) { rooms += r; panes += p; }
  return pack.finish({ names: OPAQUE, materials, images, parts, rooms, panes });
}
