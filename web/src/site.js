// The site (k16.glb and kvartal.glb: 8 houses, the garages, the yard, the quarter) as few meshes for Godot, which has no
// BatchedMesh. The meshes of one section and one material are one mesh. The leaves of the doors and the panes are such
// meshes too: each vertex has the number of its door and of its pane, and the shader turns or hides it
// (game/world/site.gdshader). The numbers are those of the server: the order of the houses, then `n` of the build.
import { createPack } from './pack.js';
import { IDENTITY, matrixOf, multiply, place, readFlat, turn } from './readFlat.js';
import { CLASSES, surfaceOf } from './surfaces.js';
import { laySiteRoads } from './territory/siteRoads.js';
import { thin } from './territory/solid.js';
import { createHouses, cutKind, floorCode, houseOf } from './destruction/houses.js';
import { groundOf, SITE_RECT } from './destruction/ground.js';
import { vertexCode } from './destruction/plans.js';
import { siteGrid } from './destruction/siteGrid.js';

const sectionOf = (name) => /__(K0_-?\d+_-?\d+|[KJTNQ]\d|V\d\d|[A-D])(?:_|$)/.exec(name)?.[1] ?? 'col';

// The collision is in bodies of this size (m), so that a hole or a crater makes only few of them new.
const BODY = [8, 3, 8], GROUND_BODY = [16, 1000, 16], WHOLE_BODY = [32, 1000, 32], MOST = 9 * 1500;      // numbers of a body: more are divided

/** The vertices of one mesh of the result; it grows. `code` = how holes cut a vertex (destruction/plans.js `vertexCode`): a number, or one for each vertex. */
class Batch {
  constructor() { this.list = []; this.n = 0; this.i = 0; }
  add(p, m, part, code = 0) { this.list.push([p, m, part, code]); this.n += p.pos.length / 3; this.i += p.idx.length; }
  write(pack) {
    const pos = new Float32Array(3 * this.n), nor = new Float32Array(3 * this.n), uv = new Float32Array(2 * this.n), idx = new Uint32Array(this.i);
    const col = this.list.some(([p]) => p.col) ? new Float32Array(4 * this.n).fill(1) : null;
    const parts = this.list[0][2] ? new Float32Array(3 * this.n) : null;
    // a plant or a manhole goes with the ground under it: it has the place of its middle
    const cut = new Float32Array((this.middle ? 2 : 1) * this.n);
    let v = 0, t = 0;
    for (const [p, m, part, code] of this.list) {
      const count = p.pos.length / 3;
      for (let i = 0; i < count; i++) {
        pos.set(place(m, p.pos[3 * i], p.pos[3 * i + 1], p.pos[3 * i + 2]), 3 * (v + i));
        if (p.nor) nor.set(turn(m, p.nor[3 * i], p.nor[3 * i + 1], p.nor[3 * i + 2]), 3 * (v + i));
        if (parts) parts.set(part, 3 * (v + i));
      }
      if (this.middle) for (let i = 0; i < count; i++) cut.set(code, 2 * (v + i));
      else if (typeof code === 'number') cut.fill(code, v, v + count); else cut.set(code, v);
      if (p.uv) uv.set(p.uv, 2 * v);
      if (p.col) col.set(p.col, 4 * v);
      for (let i = 0; i < p.idx.length; i++) idx[t + i] = p.idx[i] + v;
      v += count;
      t += p.idx.length;
    }
    const out = { pos: pack.add(pos), nor: pack.add(nor), uv: pack.add(uv), idx: pack.add(idx), cut: pack.add(cut) };
    if (col) out.col = pack.add(col);
    if (parts) out.part = pack.add(parts);
    return out;
  }
}

/**
 * @param {ArrayBuffer} site k16.glb @param {ArrayBuffer} quarter kvartal.glb @param {object} meta k16_meta.json @param {object} kv kvartal.json
 * @param {ArrayBuffer | null} [roads] site_roads.glb: the measured roads in place of the old ones
 * @param {(bodies: object[]) => void} [keep] gets the collision for destruction/index.js
 */
export async function buildSite(site, quarter, meta, kv, roads = null, keep = null) {
  const houses = createHouses(meta, kv), pack = createPack(), files = [await readFlat(site), await readFlat(quarter)];
  const laid = roads ? await laySiteRoads(files[0], roads) : [];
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
        both: !!m.doubleSided, surface: CLASSES.indexOf(surfaceOf(m.name)), ground: groundOf(m.name) ?? null, ...m.extras });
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
  // the codes of the vertices of a part of a house
  const codes = (p, m, house, name) => {
    const { kind, floor } = house < 0 ? { kind: 0 } : cutKind(houses[house], name);
    if (!kind || !floor) return vertexCode(kind);
    const out = new Float32Array(p.pos.length / 3), at = (v) => place(m, p.pos[3 * v], p.pos[3 * v + 1], p.pos[3 * v + 2]);
    for (let i = 0; i < p.idx.length; i += 3) out[p.idx[i]] = out[p.idx[i + 1]] = out[p.idx[i + 2]] = floorCode(houses[house], kind, at(p.idx[i]), at(p.idx[i + 1]), at(p.idx[i + 2]));
    return out;
  };
  const batch = (section, kind, material, data) => {
    const key = `${section}|${kind}|${material}`;
    if (!batches.has(key)) {
      batches.set(key, { section, kind, material, ...data, batch: new Batch() });
      batches.get(key).batch.middle = kind === 'prop';
    }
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
      const node = doc.nodes[root], name = node.name ?? '', base = name.split('__')[0], house = houseOf(name);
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
        visit(root, IDENTITY, (p, m, mat) => batch(`P${paneHouse(pane)}_${Math.floor(meta.panes[pane]?.o[0] / 32 || 0)}`, 'part', mat, { house: paneHouse(pane) }).add(p, m, [0, 0, pane + 1], vertexCode(2)));
        continue;
      }
      const section = sectionOf(name);
      if (base === 'solid' || base === 'col') {
        visit(root, IDENTITY, (p, m, mat) => {
          // the yard of a house (`_site`) is never cut by holes, as the ground
          // bullets and the aim go through the wire fence of the water tower, players do not
          const veil = materials[mat].name === 'k16_wt_mesh';
          const { surface, ground } = materials[mat], yard = house < 0 || (/_site$/.test(name) && !/__Q[1-8]_/.test(name));
          const size = ground !== null ? GROUND_BODY : yard || (house === 7 && cutKind(houses[7], name).kind === 0) ? WHOLE_BODY : BODY;
          for (let i = 0; i < p.idx.length; i += 3) {
            const t = [0, 1, 2].map((k) => { const v = 3 * p.idx[i + k]; return place(m, p.pos[v], p.pos[v + 1], p.pos[v + 2]); });
            if (thin(t.flat(), 0, 3, 6)) continue;
            const cell = [0, 1, 2].map((k) => Math.floor((t[0][k] + t[1][k] + t[2][k]) / 3 / size[k]));
            const key = `${house}|${section}|${surface}|${ground}|${yard}|${veil}|${cell}`;
            let to = solids.get(key);
            if (!to) solids.set(key, to = { house, section, surface, ground, yard, veil, list: [] });
            to.list.push(...t[0], ...t[1], ...t[2]);
          }
        });
        if (base === 'col') continue;
      }
      const prop = base.startsWith('prop'), middle = [0, 0];
      if (prop) {
        const lo = [Infinity, Infinity], hi = [-Infinity, -Infinity];
        visit(root, IDENTITY, (p, m) => { for (let v = 0; v < p.pos.length; v += 3) { const q = place(m, p.pos[v], p.pos[v + 1], p.pos[v + 2]); for (const k of [0, 1]) { lo[k] = Math.min(lo[k], q[2 * k]); hi[k] = Math.max(hi[k], q[2 * k]); } } });
        for (const k of [0, 1]) middle[k] = (lo[k] + hi[k]) / 2;
      }
      visit(root, IDENTITY, (p, m, mat) => batch(section + (base === 'pond_leaves' ? name : ''), prop ? 'prop' : 'static', mat, { house }).add(p, m, null, prop ? middle : codes(p, m, house, name)));
    }
  }

  // the number of a door = its place in this list
  doors.sort((a, b) => a.house - b.house || a.n - b.n);
  for (const [i, d] of doors.entries()) {
    const lid = d.kind === 'hatch' || d.kind === 'lift';
    for (const [p, m, mat, pane] of d.parts) batch(`D${d.house}_${d.section}`, 'part', mat, { house: d.house }).add(p, m, [i + 1, lid ? 1 : 0, pane + 1], vertexCode(houses[d.house].key === 'G' ? 0 : 2));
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

  const divide = (list) => {
    if (list.length <= MOST) return [list];
    // at the middle of the longer side of the ground
    const mid = [0, 2].map((k) => { const v = []; for (let i = 0; i < list.length; i += 9) v.push(list[i + k] + list[i + 3 + k] + list[i + 6 + k]); return v.sort((a, b) => a - b); });
    const k = mid[0].at(-1) - mid[0][0] > mid[1].at(-1) - mid[1][0] ? 0 : 1, at = mid[k][mid[k].length >> 1], parts = [[], []];
    for (let i = 0; i < list.length; i += 9) parts[list[i + 2 * k] + list[i + 3 + 2 * k] + list[i + 6 + 2 * k] < at ? 0 : 1].push(...list.slice(i, i + 9));
    return parts.some((p) => !p.length) ? [list] : parts.flatMap(divide);
  };
  for (const { material, ...road } of laid) solids.set(road, { house: -1, ...road, surface: CLASSES.indexOf(surfaceOf(material)), yard: true });
  const bodies = [...solids.values()].flatMap(({ list, ...b }) => divide(list).map((part) => ({ ...b, faces: Float32Array.from(part) })));
  keep?.(bodies);
  const ground = siteGrid(bodies.filter((b) => b.house < 0 && b.ground !== null).map((b) => ({ pos: b.faces })), SITE_RECT, 1);
  const collision = bodies.map((b) => ({ ...b, faces: pack.add(b.faces) }));
  return pack.finish({
    ground: { ...ground, h: pack.add(ground.h) },
    materials, images, classes: CLASSES,
    batches: [...batches.values()].map(({ batch: b, ...rest }) => ({ ...rest, ...b.write(pack) })),
    doors: doors.map(({ parts, node, ...d }) => d), collision, floors: pack.add(new Float32Array(floors.flat())),
  });
}
