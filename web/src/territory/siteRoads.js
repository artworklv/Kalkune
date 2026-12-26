// The measured public roads on the ground of the site (site_roads.glb): the triangles of k16.glb that the new surface replaces
// go, and so do the loose stones that lay on them. The new surface collides here, with the site: a player never stands on a
// hole. The module `territory` draws it.
import { matrixOf, multiply, place } from '../readFlat.js';
import { trisOf } from './cuts.js';
import { groundOf } from './ground.js';
import { readTile } from './readTile.js';
import { siteGrid } from './siteGrid.js';

const NODE = /^solid__K0_-?\d+_-?\d+$/, CURBS = 'solid__K0_curbs', STONES = 'k16_kv_track', CELL = 32;
const SITE = [-240, -240, 304, 240];      // the rectangle of the site [x0, z0, x1, z1]: the tiles of the territory begin there

/**
 * Lays the roads into `file` (k16.glb, readFlat.js): its `primitive` gives the rest of the old ground from now on.
 * @param {ArrayBuffer | null} roads   site_roads.glb
 * @returns {Promise<{ solids: object[], grid: object }>} the faces of the new surface by square of 32 m and material; the height of the ground each metre
 */
export async function laySiteRoads(file, roads) {
  const { doc } = file, read = file.primitive, prims = [];
  const visit = (i, up, root) => {
    const n = doc.nodes[i], m = multiply(up, matrixOf(n)), name = root ?? n.name ?? '';
    for (const p of doc.meshes[n.mesh]?.primitives ?? []) prims.push({ name, material: doc.materials[p.material].name, p, m });
    for (const c of n.children ?? []) visit(c, m, name);
  };
  for (const i of doc.scenes[doc.scene ?? 0].nodes) visit(i, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

  const left = new Map(), cell = 4, grid = new Map(), solids = new Map();
  const keep = (p, gone) => {
    const own = read(p), idx = [];
    for (let t = 0; t < own.idx.length; t += 3) if (!gone(t, own)) idx.push(own.idx[t], own.idx[t + 1], own.idx[t + 2]);
    left.set(p, { ...own, idx: Uint32Array.from(idx) });
  };
  let meshes = [];
  if (roads) {
    let extras;
    ({ meshes, detail: extras } = await readTile(roads));
    for (const [key, cut] of [...Object.entries(extras.gcut), ...(extras.ccut ? [[CURBS, extras.ccut]] : [])]) {
      const [name, material] = key.split('|'), of = prims.find((x) => x.name === name && (!material || x.material === material)), own = of && read(of.p), gone = trisOf(cut);
      // all or nothing: the file fits only the k16.glb that it was made for
      if (own?.idx.length !== cut.n) throw new Error('site_roads.glb is not of this k16.glb');
      for (const t of gone) {
        const q = [0, 1, 2].flatMap((k) => { const v = 3 * own.idx[3 * t + k], [x, , z] = place(of.m, own.pos[v], own.pos[v + 1], own.pos[v + 2]); return [x, z]; });
        const [ax, az, bx, bz, cx, cz] = q;
        for (let i = Math.floor(Math.min(ax, bx, cx) / cell); i <= Math.floor(Math.max(ax, bx, cx) / cell); i++) for (let j = Math.floor(Math.min(az, bz, cz) / cell); j <= Math.floor(Math.max(az, bz, cz) / cell); j++) {
          const at = `${i},${j}`;
          if (!grid.has(at)) grid.set(at, []);
          grid.get(at).push(q);
        }
      }
      keep(of.p, (t) => gone.has(t / 3));
    }
    const side = (ax, az, bx, bz, x, z) => (bx - ax) * (z - az) - (bz - az) * (x - ax);
    const over = (x, z) => (grid.get(`${Math.floor(x / cell)},${Math.floor(z / cell)}`) ?? []).some(([ax, az, bx, bz, cx, cz]) => {
      const a = side(ax, az, bx, bz, x, z), b = side(bx, bz, cx, cz, x, z), c = side(cx, cz, ax, az, x, z);
      return (a >= 0 && b >= 0 && c >= 0) || (a <= 0 && b <= 0 && c <= 0);
    });
    for (const { material, p, m } of prims) {
      if (material !== STONES) continue;
      keep(p, (t, own) => {
        let x = 0, z = 0;
        for (let k = 0; k < 3; k++) { const v = 3 * own.idx[t + k], at = place(m, own.pos[v], own.pos[v + 1], own.pos[v + 2]); x += at[0] / 3; z += at[2] / 3; }
        return over(x, z);
      });
    }
    file.primitive = (p) => left.get(p) ?? read(p);
    for (const mesh of doc.meshes) mesh.primitives = mesh.primitives.filter((p) => left.get(p)?.idx.length !== 0);
  }

  const ground = prims.filter((x) => NODE.test(x.name)).map(({ p, m }) => {
    const { pos: from, idx } = file.primitive(p), pos = new Float32Array(from.length);
    for (let v = 0; v < pos.length; v += 3) pos.set(place(m, from[v], from[v + 1], from[v + 2]), v);
    return { pos, idx };
  });
  for (const m of meshes) {
    if (!m.name.startsWith('solid__')) continue;
    ground.push(m);
    for (let t = 0; t < m.idx.length; t += 3) {
      const v = [m.idx[t], m.idx[t + 1], m.idx[t + 2]], at = (k) => Math.floor((m.pos[3 * v[0] + k] + m.pos[3 * v[1] + k] + m.pos[3 * v[2] + k]) / 3 / CELL);
      const section = `R${at(0)}_${at(2)}`, key = `${section}|${m.material}`;
      if (!solids.has(key)) solids.set(key, { section, material: m.material, ground: groundOf(m.material), list: [] });
      for (const k of [v[0], v[2], v[1]]) solids.get(key).list.push(m.pos[3 * k], m.pos[3 * k + 1], m.pos[3 * k + 2]);
    }
  }
  return { solids: [...solids.values()].map(({ list, ...s }) => ({ ...s, faces: Float32Array.from(list) })), grid: siteGrid(ground, SITE, 1) };
}
