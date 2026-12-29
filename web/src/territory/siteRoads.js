// The measured public roads on the ground of the site (site_roads.glb): the triangles of k16.glb that the new surface replaces
// go, and so do the loose stones that lay on them. The new surface collides here, with the site: a player never stands on a
// hole. The module `territory` draws the roads; the new lawn and the edge of the old asphalt are drawn here with the materials of the site.
import { matrixOf, multiply, place } from '../readFlat.js';
import { trisOf } from './cuts.js';
import { groundOf, SITE_RECT } from '../destruction/ground.js';
import { readTile } from './readTile.js';
import { byGround, meshOf, scraps, smoothEdge, squares } from './roadEdge.js';
import { thin } from './solid.js';
import { onRelief, reliefOf } from '../yardGround.js';

/** The surfaces of site_roads.glb that share borders with the old ground. */
export const ROAD_GROUND = /^solid__rd_.*_pv_(tar|dirt|gravel|town_grass)$/;
const NODE = /^solid__K0_-?\d+_-?\d+$/, CURBS = 'solid__K0_curbs', STONES = 'k16_kv_track', ASPHALT = 'k16_asphalt', LAWN = 'k16_town_grass', TAR = 'k16_dt_rd_tar', DIRT = 'k16_dt_rd_dirt', SITE = { grass: 'k16_grass', asphalt: ASPHALT, yard: 'k16_gar_dirt', dirt: 'k16_dirt' }, DRAW = 64, CELL = 16;      // m: a body, as the ground of the site

/**
 * Lays the roads into `file` (k16.glb, readFlat.js): its `primitive` gives the rest of the old ground from now on.
 * @param {ArrayBuffer} roads   site_roads.glb
 * @param {object} heights       `ground` of k16_meta.json: the relief under both
 * @returns {Promise<{ solids: object[], meshes: object[] }>} the faces of the new surface by square and material: { section, material, ground, list }; what the site draws: { section, material, mesh }
 */
export async function laySiteRoads(file, roads, heights) {
  const { doc } = file, read = file.primitive, prims = [];
  const visit = (i, up, root) => {
    const n = doc.nodes[i], m = multiply(up, matrixOf(n)), name = root ?? n.name ?? '';
    for (const p of doc.meshes[n.mesh]?.primitives ?? []) prims.push({ name, material: doc.materials[p.material].name, p, m });
    for (const c of n.children ?? []) visit(c, m, name);
  };
  for (const i of doc.scenes[doc.scene ?? 0].nodes) visit(i, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

  const left = new Map(), cell = 4, grid = new Map(), solids = new Map();
  const keep = (p, gone) => {
    const own = file.primitive(p), idx = [];
    for (let t = 0; t < own.idx.length; t += 3) if (!gone(t, own)) idx.push(own.idx[t], own.idx[t + 1], own.idx[t + 2]);
    left.set(p, { ...own, idx: Uint32Array.from(idx) });
  };
  const relief = reliefOf(heights), { meshes: raw, detail: extras } = await readTile(roads), meshes = raw.map((m) => (ROAD_GROUND.test(m.name) ? onRelief(m, relief) : m));
  for (const { idx } of meshes) for (let t = 0; t < idx.length; t += 3) [idx[t + 1], idx[t + 2]] = [idx[t + 2], idx[t + 1]];      // the front faces of k16.glb are turned already (flattenGlb.js)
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
  for (const { name, p } of prims) if (NODE.test(name)) left.set(p, onRelief(file.primitive(p), relief));
  // all nodes of the ground stand at the origin: their vertices are in game axes
  const ground = prims.filter((x) => NODE.test(x.name)).map((x) => ({ ...x, mesh: file.primitive(x.p) }));
  const covers = meshes.filter((m) => m.name.startsWith('solid__')).flatMap((m) => {
    if (m.material !== TAR && m.material !== DIRT) return [{ material: m.material, mesh: m }];
    const parts = scraps(m), [rest, small] = parts;
    if (m.material === TAR) return [{ material: TAR, mesh: rest }, { material: ASPHALT, mesh: { ...small, col: null } }];
    // pale splinters of a dirt road lay in the yard of the garages: they get the ground round them
    const soils = ground.filter((x) => x.material === SITE.yard || x.material === SITE.dirt).map((x) => [x.material, x.mesh]);
    return [{ material: DIRT, mesh: rest }, ...[...byGround(parts, soils, LAWN)].map(([material, mesh]) => ({ material, mesh: { ...mesh, col: null } }))];
  });
  const of = (list, test) => list.filter((x) => test(x.material)).map((x) => x.mesh), hard = (n) => n !== ASPHALT;
  const edge = smoothEdge({ asphalt: [...of(ground, (n) => !hard(n)), ...of(covers, (n) => !hard(n))], grass: of(covers, (n) => n === LAWN), hard: of(covers, (n) => n !== LAWN && hard(n)), soft: of(ground, hard) }, SITE_RECT);
  for (const { p, mesh } of ground) { const cut = edge.cut.get(mesh); if (cut) keep(p, (t) => cut.has(t)); }
  for (const mesh of doc.meshes) mesh.primitives = mesh.primitives.filter((p) => left.get(p)?.idx.length !== 0);

  const add = (material, x) => {
    if (thin(x, 0, 3, 6)) return;
    const at = (k) => Math.floor((x[k] + x[k + 3] + x[k + 6]) / 3 / CELL), section = `R${at(0)}_${at(2)}`, key = `${section}|${material}`;
    if (!solids.has(key)) solids.set(key, { section, material, ground: groundOf(material) ?? null, list: [] });
    solids.get(key).list.push(...x);
  };
  const out = [];
  for (const { material, mesh } of covers) {
    const { pos, idx } = mesh, cut = edge.cut.get(mesh), kind = material === LAWN ? 'grass' : Object.keys(SITE).find((k) => SITE[k] === material) ?? null;
    for (let t = 0; t < idx.length; t += 3) if (!cut?.has(t)) add(material, [0, 1, 2].flatMap((k) => { const v = 3 * idx[t + k]; return [pos[v], pos[v + 1], pos[v + 2]]; }));
    if (kind) for (const q of squares(mesh, DRAW, cut, kind)) out.push({ ...q, material: SITE[kind] });
  }
  for (const kind of ['grass', 'asphalt']) {
    const by = new Map();
    for (const t of edge[kind]) {
      add(SITE[kind], t.flatMap((p) => p.slice(0, 3)));
      const section = `R${Math.floor(t[0][0] / DRAW)}_${Math.floor(t[0][2] / DRAW)}`;
      if (!by.has(section)) by.set(section, []);
      by.get(section).push(t);
    }
    for (const [section, list] of by) out.push({ section, material: SITE[kind], mesh: meshOf(list, kind) });
  }
  return { solids: [...solids.values()], meshes: out };
}
