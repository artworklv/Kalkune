// The site (k16.glb and kvartal.glb: 8 houses, the garages, the yard, the quarter) as few meshes for Godot, which has no
// BatchedMesh. The meshes of one section and one material are one mesh. The leaves of the doors and the panes are such
// meshes too: each vertex has the number of its door and of its pane, and the shader turns or hides it
// (game/world/site.gdshader). The numbers are those of the server: the order of the houses, then `n` of the build.
import { createPack } from './pack.js';
import { IDENTITY, matrixOf, multiply, place, readFlat, turn } from './readFlat.js';
import { CLASSES, surfaceOf } from './surfaces.js';

// the houses in the order of the server (houses.js of the old game)
const HOUSES = [/^(?:(?:solid|deco|glass)__[A-D]_|col$|door_(?![KJTNQV])|prop_(?!K20_))/, /^(?:(?:solid|deco|glass)__K[1-5]_|col__K18$|door_K[1-5]_)/,
  /^(?:(?:solid|deco|glass)__K[6-9]_|col__K20$|door_K20_|prop_K20_)/, /^(?:(?:solid|deco|glass)__J[1-3]_|col__K14$|door_J[1-3]_)/,
  /^(?:(?:solid|deco|glass)__T[12]_|door_T[12]_)/, /^(?:(?:solid|deco|glass)__N[1-5]_|door_N[1-5]_)/, /^(?:(?:solid|deco)__Q\d_|col__Q\d_|door_Q\d_)/,
  /^(?:(?:solid|deco)__V\d\d_|col__V$|door_V\d\d_)/];

const sectionOf = (name) => /__(K0_-?\d+_-?\d+|[KJTNQ]\d|V\d\d|[A-D])(?:_|$)/.exec(name)?.[1] ?? 'col';

/** The vertices of one mesh of the result; it grows. */
class Batch {
  constructor() { this.list = []; this.n = 0; this.i = 0; }
  add(p, m, part) { this.list.push([p, m, part]); this.n += p.pos.length / 3; this.i += p.idx.length; }
  write(pack) {
    const pos = new Float32Array(3 * this.n), nor = new Float32Array(3 * this.n), uv = new Float32Array(2 * this.n), idx = new Uint32Array(this.i);
    const col = this.list.some(([p]) => p.col) ? new Float32Array(4 * this.n).fill(1) : null;
    const parts = this.list[0][2] ? new Float32Array(3 * this.n) : null;
    let v = 0, t = 0;
    for (const [p, m, part] of this.list) {
      const count = p.pos.length / 3;
      for (let i = 0; i < count; i++) {
        pos.set(place(m, p.pos[3 * i], p.pos[3 * i + 1], p.pos[3 * i + 2]), 3 * (v + i));
        if (p.nor) nor.set(turn(m, p.nor[3 * i], p.nor[3 * i + 1], p.nor[3 * i + 2]), 3 * (v + i));
        if (parts) parts.set(part, 3 * (v + i));
      }
      if (p.uv) uv.set(p.uv, 2 * v);
      if (p.col) col.set(p.col, 4 * v);
      for (let i = 0; i < p.idx.length; i++) idx[t + i] = p.idx[i] + v;
      v += count;
      t += p.idx.length;
    }
    const out = { pos: pack.add(pos), nor: pack.add(nor), uv: pack.add(uv), idx: pack.add(idx) };
    if (col) out.col = pack.add(col);
    if (parts) out.part = pack.add(parts);
    return out;
  }
}

/** @param {ArrayBuffer} site k16.glb @param {ArrayBuffer} quarter kvartal.glb @param {object} meta k16_meta.json @param {object} kv kvartal.json */
export async function buildSite(site, quarter, meta, kv) {
  const pack = createPack(), files = [await readFlat(site), await readFlat(quarter)];
  // the materials: one of kvartal.glb with a known name is that one
  const materials = [], images = [], byName = new Map(), indexOf = [];
  for (const [f, { doc, image }] of files.entries()) {
    const first = images.length;
    for (let i = 0; i < (doc.images?.length ?? 0); i++) images.push({ run: pack.add(image(i)), type: doc.images[i].mimeType });
    const texture = (t) => (t ? { image: first + (doc.textures[t.index].extensions?.KHR_texture_basisu ?? doc.textures[t.index]).source, scale: t.scale ?? 1,
      nearest: doc.samplers?.[doc.textures[t.index].sampler ?? 0]?.minFilter === 9984 } : null);
    indexOf[f] = doc.materials.map((m) => {
      if (byName.has(m.name)) return byName.get(m.name);
      const p = m.pbrMetallicRoughness ?? {};
      materials.push({ name: m.name, color: p.baseColorFactor ?? [1, 1, 1, 1], rough: p.roughnessFactor ?? 1, metal: p.metallicFactor ?? 1, map: texture(p.baseColorTexture),
        orm: texture(p.metallicRoughnessTexture), normal: texture(m.normalTexture), emissive: m.emissiveFactor ?? null, alpha: m.alphaMode ?? 'OPAQUE', cutoff: m.alphaCutoff ?? 0.5,
        both: !!m.doubleSided, surface: CLASSES.indexOf(surfaceOf(m.name)), ...m.extras });
      byName.set(m.name, materials.length - 1);
      return materials.length - 1;
    });
  }

  const doors = [], batches = new Map(), solids = new Map();
  const paneStart = [0];
  for (const h of [...meta.houses, kv.houses]) paneStart.push(paneStart.at(-1) + h.panes);
  const paneIndex = (name) => { const m = /^pane__(v|extra)?(\d+)$/.exec(name ?? ''); return m ? +m[2] + (m[1] === 'v' ? paneStart[meta.houses.length] : m[1] === 'extra' ? paneStart.at(-1) : 0) : -1; };
  const extras = meta.extraPanes ?? [];
  const paneHouse = (i) => (i >= paneStart.at(-1) ? extras[i - paneStart.at(-1)].h : paneStart.findIndex((s, h) => i >= s && i < paneStart[h + 1]));
  const batch = (section, kind, material, data) => {
    const key = `${section}|${kind}|${material}`;
    if (!batches.has(key)) batches.set(key, { section, kind, material, ...data, batch: new Batch() });
    return batches.get(key).batch;
  };

  for (const [f, file] of files.entries()) {
    const { doc } = file;
    const visit = (i, up, fn) => {
      const n = doc.nodes[i], m = multiply(up, matrixOf(n));
      if (n.mesh !== undefined) for (const p of doc.meshes[n.mesh].primitives) fn(file.primitive(p), m, indexOf[f][p.material], n.name);
      for (const c of n.children ?? []) visit(c, m, fn);
    };
    for (const root of doc.scenes[doc.scene ?? 0].nodes) {
      const node = doc.nodes[root], name = node.name ?? '', base = name.split('__')[0], house = HOUSES.findIndex((r) => r.test(name));
      if (name.startsWith('door_')) {
        const m = matrixOf(node), lo = [Infinity, Infinity, Infinity], hi = [-Infinity, -Infinity, -Infinity];
        const door = { node, name, house, n: node.extras.n, kind: node.extras.kind ?? 'door', open: node.extras.open ?? Math.PI / 2, fixed: !!node.extras.fixed, at: m.slice(12, 15), quat: node.rotation ?? [0, 0, 0, 1],
          box: [lo, hi], section: name.startsWith('door_K20_') ? 'K20' : /^door_([KJTNQV]\d+)_/.exec(name)?.[1] ?? /^door_[A-Z]\w*?_([A-D])_/.exec(name)?.[1] ?? /^door_([A-D])_/.exec(name)?.[1] ?? 'A', parts: [] };
        visit(root, IDENTITY, (p, w, mat, title) => {
          door.parts.push([p, w, mat, paneIndex(title)]);
        });
        const local = (i, up) => {
          const n = doc.nodes[i];
          if (n.mesh !== undefined) for (const p of doc.meshes[n.mesh].primitives) {
            const { pos } = file.primitive(p);
            for (let v = 0; v < pos.length; v += 3) place(up, pos[v], pos[v + 1], pos[v + 2]).forEach((c, a) => { lo[a] = Math.min(lo[a], c); hi[a] = Math.max(hi[a], c); });
          }
          for (const c of n.children ?? []) local(c, multiply(up, matrixOf(doc.nodes[c])));
        };
        local(root, IDENTITY);
        doors.push(door);
        continue;
      }
      const pane = paneIndex(name);
      if (pane >= 0) {
        visit(root, IDENTITY, (p, m, mat) => batch(`P${paneHouse(pane)}_${Math.floor(meta.panes[pane]?.o[0] / 32 || 0)}`, 'part', mat, { house: paneHouse(pane) }).add(p, m, [0, 0, pane + 1]));
        continue;
      }
      const section = sectionOf(name);
      if (base === 'solid' || base === 'col') {
        visit(root, IDENTITY, (p, m, mat) => {
          const key = `${house}|${section}|${materials[mat].surface}`;
          if (!solids.has(key)) solids.set(key, { house, section, surface: materials[mat].surface, list: [] });
          solids.get(key).list.push([p, m]);
        });
        if (base === 'col') continue;
      }
      visit(root, IDENTITY, (p, m, mat) => batch(section + (base === 'pond_leaves' ? name : ''), base.startsWith('prop') ? 'prop' : 'static', mat, { house }).add(p, m, null));
    }
  }

  // the number of a door = its place in this list
  doors.sort((a, b) => a.house - b.house || a.n - b.n);
  for (const [i, d] of doors.entries()) {
    const lid = d.kind === 'hatch' || d.kind === 'lift';
    for (const [p, m, mat, pane] of d.parts) batch(`D${d.house}_${d.section}`, 'part', mat, { house: d.house }).add(p, m, [i + 1, lid ? 1 : 0, pane + 1]);
  }

  // the floor finishes (parquet, linoleum, tile, grating) are not in the collision: the steps need them (game/audio/floors.gd)
  const floors = [];
  const finish = (p, m, mat) => {
    if (/^k16_furn_(?!carpet)/.test(materials[mat].name)) return;      // the top of a table is no floor; a carpet is
    for (let t = 0; t < p.idx.length; t += 3) {
      const [a, b, c] = [0, 1, 2].map((k) => { const v = 3 * p.idx[t + k]; return place(m, p.pos[v], p.pos[v + 1], p.pos[v + 2]); });
      const x = (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1]), y = (b[2] - a[2]) * (c[0] - a[0]) - (b[0] - a[0]) * (c[2] - a[2]), z = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
      const n = Math.hypot(x, y, z);
      if (n > 0.02 && -y / n > 0.9) floors.push([...a, ...b, ...c, materials[mat].surface]);
    }
  };
  for (const [f, file] of files.entries()) {
    const visit = (i, up) => {
      const n = file.doc.nodes[i], m = multiply(up, matrixOf(n));
      if (n.mesh !== undefined) for (const p of file.doc.meshes[n.mesh].primitives) finish(file.primitive(p), m, indexOf[f][p.material]);
      for (const c of n.children ?? []) visit(c, m);
    };
    for (const root of file.doc.scenes[file.doc.scene ?? 0].nodes) if (file.doc.nodes[root].name?.startsWith('deco__')) visit(root, IDENTITY);
  }

  const collision = [];
  for (const { house, section, surface, list } of solids.values()) {
    const faces = new Float32Array(3 * list.reduce((n, [p]) => n + p.idx.length, 0));
    let at = 0;
    for (const [p, m] of list) for (const v of p.idx) { faces.set(place(m, p.pos[3 * v], p.pos[3 * v + 1], p.pos[3 * v + 2]), at); at += 3; }
    collision.push({ house, section, surface, faces: pack.add(faces) });
  }
  return pack.finish({
    materials, images, classes: CLASSES,
    batches: [...batches.values()].map(({ batch: b, ...rest }) => ({ ...rest, ...b.write(pack) })),
    doors: doors.map(({ parts, node, ...d }) => d), collision, floors: pack.add(new Float32Array(floors.flat())),
  });
}
