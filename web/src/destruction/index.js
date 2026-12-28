// The destruction of the site: one state in one worker of the page (the worker that built the site has its triangles). The game
// (game/destruction/destruction.gd) asks with JSON and gets a Pack with everything that changed: the layers of the hole fields,
// the faces of the bodies, the pages of the crater map, the meshes of the soil, of the broken edges and of the balconies.
import { createPack } from '../pack.js';
import { createHouses } from './houses.js';
import { HoleField } from './field.js';
import { clipHoles, createRule, createSolids } from './solid.js';
import { createLiners } from './liners.js';
import { balconiesOf, createBalconies } from './balconies.js';
import { createTerrain, PAGE, PAGE_W } from './terrain.js';
import { rulesOf, vertexCode } from './plans.js';
import { SITE_RECT } from './ground.js';
import { LATTICE } from './noise.js';
import { siteGrid } from './siteGrid.js';
import { fracture } from './glass.js';
import { breakLeaf, HOLE, PIECES } from './leaf.js';
import { matrixOf, multiply, place, turn } from '../readFlat.js';

const SLAB_CUT = -0.35;      // a hole cuts slabs only this deep inside its sphere (metres)
const MOST = 600000;
const LAYERS = 256;          // of the crater map; layer 0 finds the page, the last one has the noise of the edges

const floats = (text) => { const s = atob(text), b = new Uint8Array(s.length); for (let i = 0; i < b.length; i++) b[i] = s.charCodeAt(i); return new Float32Array(b.buffer); };

/** The frame of a door the other way. */
function inverseOf([x, y, z, w], at) {
  const m = matrixOf({ rotation: [-x, -y, -z, w] }), o = place(m, ...at);
  return [...m.slice(0, 12), -o[0], -o[1], -o[2], 1];
}

/**
 * @param {object} meta k16_meta.json @param {object} kv kvartal.json
 * @param {object[]} bodies the collision of site.js, each with `faces` as Float32Array
 * @param {(object | null)[]} [leaves] the leaves of the doors that the dead can break (`leafOf` of site.js)
 */
export function createDestruction(meta, kv, bodies, leaves = []) {
  const insts = createHouses(meta, kv).map((h) => {
    const slabCut = h.plan.slabCut ?? SLAB_CUT, turned = h.turned;
    const H = {
      ...h, slabCut, rule: createRule(h.plan, slabCut), field: new HoleField(h.plan.field), holes: [], holesW: [], balconies: balconiesOf(h.plan), low: false,
      get cutting() { return H.field.count > 0 || H.field.boxes > 0; },
      sdf: (x, y, z) => H.field.read(0, x, y, z),
      boxSdf: (x, y, z) => (H.field.boxes ? H.field.read(1, x, y, z) : 1),
      // the sphere (frame of the house) reaches the box of the field
      reaches(x, y, z, r) {
        const f = H.field, c = f.cell;
        return x + r > f.x0 && x - r < f.x0 + f.nx * c && y + r > f.y0 && y - r < f.y0 + f.ny * c && z + r > f.z0 && z - r < f.z0 + f.nz * c && (!h.plan.near || h.plan.near(x, z, r));
      },
      push(x, y, z, r) {
        H.holes.push([x, y, z, r]);
        const [gx, gz] = turned ? H.world(x, z) : [x, z];
        H.holesW.push([gx, y + H.y, gz, r]);
        H.field.add(x, y, z, r);
        if (y - r < h.plan.ground) H.low = true;      // the earth behind a basement wall shows
      },
    };
    H.liners = createLiners(H);
    return H;
  });
  const drawn = [];
  for (const b of bodies) if (b.ground !== null && b.house < 0) drawn.push({ pos: b.faces });
  const terrain = createTerrain({
    houses: insts, ground: meta.ground,
    grids: [meta.wt.ground, meta.gar.ground, siteGrid(drawn, SITE_RECT)],
  });
  terrain.addBlocks([...meta.gar.rows.map((r) => r.flat()), ...kv.parts.flatMap(({ x, z, yaw, rects }) => {
    const c = Math.cos(yaw), t = -Math.sin(yaw);
    return rects.map(([x0, y0, x1, y1]) => [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].flatMap(([a, b]) => [x + a * c - b * t, z + a * t + b * c]));
  })]);
  const solids = createSolids(bodies, insts, terrain);
  terrain.setTriangles(solids.ground);
  for (const H of insts) H.falls = createBalconies(H, solids, terrain);

  // distance of a game point to the footprint of a house (0 inside); the garages and the quarter are far away for this rule
  function footprint(H, x, z) {
    const [lx, lz] = H.local(x, z);
    return Math.min(...H.plan.out.map((r) => Math.hypot(Math.max(r[0] - lx, 0, lx - r[2]), Math.max(r[1] - lz, 0, lz - r[3]))));
  }
  /** The house nearest to a game point (ties: the lowest index, as the server). */
  const nearest = (x, z) => insts.reduce((a, H) => { const d = footprint(H, x, z); return d < a.d ? { d, H } : a; }, { d: Infinity, H: null }).H;

  // ---------------------------------------------------------------- the pages of the crater map in the layers of the texture
  const pages = new Map();      // "i,k" -> { i, k, layer }
  const free = Array.from({ length: LAYERS - 2 }, (_, i) => LAYERS - 2 - i);
  let eye = [0, 0];
  const pageKey = (i, k) => `${i},${k}`, cellOf = (i, k) => ((i % PAGE_W) + PAGE_W) % PAGE_W + PAGE_W * (((k % PAGE_W) + PAGE_W) % PAGE_W);
  const known = new Map();      // all pages with a changed square
  /** Gives layers to the pages nearest to the eye; writes the new ones and those of `dirty`. */
  function layPages(dirty, pack, out) {
    const far = (p) => Math.hypot(-100 + (p.i + 0.5) * PAGE / 4 - eye[0], -92 + (p.k + 0.5) * PAGE / 4 - eye[1]);
    const taken = new Set(), want = [];
    for (const p of [...known.values()].sort((a, b) => far(a) - far(b))) {
      const c = cellOf(p.i, p.k);
      if (want.length >= LAYERS - 2 || taken.has(c)) continue;
      taken.add(c);
      want.push(p);
    }
    const keep = new Set(want), before = pages.size;
    let changed = false;
    for (const [key, p] of pages) if (!keep.has(p)) { free.push(p.layer); p.layer = 0; pages.delete(key); changed = true; }
    for (const p of want) {
      const key = pageKey(p.i, p.k), fresh = !p.layer;
      if (fresh) { p.layer = free.pop(); pages.set(key, p); changed = true; }
      if (!fresh && !dirty.has(key)) continue;
      const { map, kinds } = terrain.page(p.i, p.k);
      out.pages.push({ layer: p.layer, i: p.i, k: p.k, map: pack.add(map), kinds: pack.add(kinds) });
    }
    if (!changed && before === pages.size && !out.pages.length) return;
    const find = new Uint16Array(PAGE_W * PAGE_W * 4), h = terrain.half;
    for (const p of pages.values()) find.set([h(p.layer), h(p.i), h(p.k), h(1)], 4 * cellOf(p.i, p.k));
    out.find = pack.add(find);
  }

  // ---------------------------------------------------------------- what changed since the last answer
  const stale = new Set();      // bodies
  const touch = (box) => { for (const s of solids.near(box)) stale.add(s); };
  const sphere = ([x, y, z, r]) => [x - r, y - r, z - r, x + r, y + r, z + r];
  const plated = new Set();
  function collect(pack, out) {
    out.fields = [];
    out.liners = [];
    out.pages = [];
    out.surfaces = [];
    out.soil = [];
    out.plates = [];
    for (const H of insts) if (H.low && !plated.has(H.id)) terrain.rim(H.id);
    const squares = terrain.take(), dirty = new Set();
    for (const s of squares) {
      out.soil.push({ key: `${s.ti},${s.tk}`, faces: pack.add(terrain.soil(s)) });
      for (const [a, b] of [[-1, -1], [0, -1], [-1, 0], [0, 0], [1, 0], [0, 1], [1, 1], [-1, 1], [1, -1]]) {
        const i = (s.ti + a) >> 2, k = (s.tk + b) >> 2, key = pageKey(i, k);
        if (!known.has(key) && a === 0 && b === 0) known.set(key, { i, k, layer: 0 });
        dirty.add(key);
      }
    }
    for (const key of dirty) {
      const p = known.get(key), m = p && terrain.mesh(p.i, p.k);
      if (p) out.surfaces.push({ key, mesh: m && { pos: pack.add(m.pos), nor: pack.add(m.nor), idx: pack.add(m.idx) } });
    }
    layPages(dirty, pack, out);
    for (const H of insts) {
      const layers = H.field.take();
      if (layers) out.fields.push({ house: H.id, from: layers.from, bytes: pack.add(layers.bytes) });
      for (const p of H.liners.take(pack)) out.liners.push({ house: H.id, ...p });
      if (H.low && (!plated.has(H.id) || squares.length)) { plated.add(H.id); out.plates.push({ house: H.id, faces: pack.add(terrain.plates(H.id, false)) }); }
    }
    cutBodies(pack, out);
  }
  // the faces of the changed bodies, at most MOST numbers in one answer: a large one stops the page. `more` = the game asks again
  function cutBodies(pack, out) {
    let n = 0;
    out.solids = [];
    for (const s of stale) {
      if (n > MOST) { out.more = true; return; }
      stale.delete(s);
      const was = s.cut, faces = solids.facesOf(s);
      if (was || s.cut) { out.solids.push({ id: s.id, faces: pack.add(faces) }); n += faces.length; }
    }
  }

  function hole([x, y, z, r], still) {
    const houses = [];
    for (const H of insts) {
      const [lx, lz] = H.local(x, z), ly = y - H.y;
      if (!H.reaches(lx, ly, lz, r)) continue;
      H.push(lx, ly, lz, r);
      H.liners.add(lx, ly, lz, r);
      houses.push(H);
      touch(sphere([x, y, z, r]));
      if (!still) falls(H, false);
    }
    return houses;
  }
  let broken = [];
  function falls(H, still) {
    for (const f of H.falls.check(still)) {
      broken.push([H, f]);
      const { lo, hi } = f.b, at = [[lo[0], lo[2]], [hi[0], lo[2]], [lo[0], hi[2]], [hi[0], hi[2]]].map(([x, z]) => H.world(x, z));
      touch([Math.min(...at.map((p) => p[0])), lo[1] + H.y, Math.min(...at.map((p) => p[1])), Math.max(...at.map((p) => p[0])), hi[1] + H.y, Math.max(...at.map((p) => p[1]))]);
    }
  }
  function crater([x, y, z, r]) {
    const c = terrain.crater(x, y, z, r);
    if (c) touch([c.box[0] - 1, -1e4, c.box[1] - 1, c.box[2] + 1, 1e4, c.box[3] + 1]);
    return c && { at: c.at, r: c.r, A: c.A, D: c.D, kind: c.kind };
  }
  function clearHouse(H) {
    for (const h of H.holesW) touch(sphere(h));
    for (const b of H.balconies) if (b.broken) { const [x, z] = H.world((b.X0 + b.X1) / 2, (b.Z0 + b.Z1) / 2); touch(sphere([x, b.Y + H.y, z, 4])); }
    H.holes.length = H.holesW.length = 0;
    H.field.clear();
    H.liners.clear();
    H.falls.clear();
    H.low = false;
    plated.delete(H.id);
  }
  function setCraters(list) {
    for (const c of terrain.craters) touch([c.box[0] - 1, -1e4, c.box[1] - 1, c.box[2] + 1, 1e4, c.box[3] + 1]);
    terrain.clear();
    return list.map(crater).filter(Boolean);
  }

  const OPS = {
    /** What does not change: the rules of the shader, the fields, the earth behind the basement walls. */
    init(q, pack) {
      const noise = new Uint16Array(PAGE_W * PAGE_W * 4);
      for (let k = 0, q = 0; k < PAGE_W; k++) for (let i = 0; i < PAGE_W; i++, q += 4) noise.fill(terrain.half(LATTICE[((k + PAGE - 1) % PAGE) * PAGE + ((i + PAGE - 1) % PAGE)]), q, q + 4);
      return {
        noise: pack.add(noise),
        houses: insts.map((H) => ({
          key: H.key, rules: pack.add(rulesOf(H.plan, H)), field: { ...H.plan.field, cell: H.field.cell }, at: [H.x, H.y, H.z], yaw: H.yaw, turned: !!H.plan.rows, ground: H.plan.ground,
          out: H.plan.rows ? [] : H.plan.out.map((r) => r.slice(0, 4)), brick: H.plan.brick, wood: H.plan.wood ?? '', slab: H.plan.slab ?? '', share: H.plan.brickShare ?? 1, plates: pack.add(terrain.plates(H.id, true)),
        })),
      };
    },
    /** A blast: `hole` and `crater` = [x, y, z, r] or null. */
    blast(q, pack) {
      const out = { houses: q.hole ? hole(q.hole, false).map((H) => H.id) : [], crater: q.crater ? crater(q.crater) : null };
      collect(pack, out);
      return out;
    },
    /** All holes and craters of the server, in its order; nothing falls. */
    state(q, pack) {
      for (const H of insts) clearHouse(H);
      const craters = setCraters(q.craters), houses = new Set();
      for (const h of q.holes) for (const H of hole(h, true)) houses.add(H);
      for (const H of houses) falls(H, true);
      const out = { houses: [...houses].map((H) => H.id), craters, reset: insts.map((H) => H.id) };
      collect(pack, out);
      return out;
    },
    /** Craters that waited for their ground. */
    craters(q, pack) {
      const out = { craters: q.list.map(crater).filter(Boolean) };
      collect(pack, out);
      return out;
    },
    /** The hole of a burrow of the dead: `at` = [x, y, z], `r` = its radius; without `at` it is closed. */
    burrow(q, pack) {
      const out = {}, b = q.at ? terrain.burrow(q.id, ...q.at, q.r) : terrain.heal(q.id);
      if (b) touch([b[0] - 1, -1e4, b[1] - 1, b[2] + 1, 1e4, b[3] + 1]);
      collect(pack, out);
      return out;
    },
    /** The house `house` stands again (-1 = all); without `craters` (those that stay) the craters go that are nearest to it. */
    restore(q, pack) {
      const list = q.house < 0 ? insts : [insts[q.house]];
      for (const H of list) clearHouse(H);
      const stay = q.craters ?? (q.house < 0 ? [] : terrain.craters.filter((c) => nearest(c.at[0], c.at[2]) !== insts[q.house]).map((c) => [...c.at, c.r]));
      const out = { reset: list.map((H) => H.id), craters: setCraters(stay) };
      collect(pack, out);
      return out;
    },
    /** The ground of the territory: `grids` of the loaded tiles, `bodies` [{ id, ground, faces }], `gone` (bodies), `left` (tiles). */
    ground(q, pack) {
      for (const key of q.left ?? []) { terrain.removeGrid(tiles.get(key)); tiles.delete(key); }
      for (const g of q.grids ?? []) if (!tiles.has(g.key)) { const grid = { ...g, unit: 'm', h: floats(g.h) }; tiles.set(g.key, grid); terrain.addGrid(grid); }
      for (const id of q.gone ?? []) solids.drop(id);
      const out = {};
      for (const b of q.bodies ?? []) stale.add(solids.set(b.id, floats(b.faces), b.ground));
      if (q.list) out.craters = q.list.map(crater).filter(Boolean);
      collect(pack, out);
      return out;
    },
    blocks(q) { terrain.addBlocks(q.rings.map(floats)); return {}; },
    /** The camera went on: other pages of the crater map come into the texture. */
    eye(q, pack) {
      eye = q.eye;
      const out = { pages: [] };
      layPages(new Set(), pack, out);
      return out;
    },
    more(q, pack) { const out = {}; cutBodies(pack, out); return out; },
    faces: (q, pack) => ({ faces: pack.add(solids.facesNear(q.at, q.r)) }),
    /** The holes of the houses of the territory in the faces of a body. */
    cut(q, pack) {
      const f = floats(q.faces), h = floats(q.holes), holes = [], out = [];
      for (let i = 0; i < h.length; i += 4) holes.push([h[i], h[i + 1], h[i + 2], h[i + 3]]);
      for (let i = 0; i < f.length; i += 9) {
        const [a, b, c] = [0, 3, 6].map((k) => [f[i + k], f[i + k + 1], f[i + k + 2]]);
        const e = [0, 1, 2].map((k) => b[k] - a[k]), g = [0, 1, 2].map((k) => c[k] - a[k]), n = [e[1] * g[2] - e[2] * g[1], e[2] * g[0] - e[0] * g[2], e[0] * g[1] - e[1] * g[0]];
        clipHoles(a, b, c, holes, Math.abs(n[1]) > 0.7 * Math.hypot(...n) ? -q.slab : 0, out);
      }
      return { faces: pack.add(Float32Array.from(out.flat())) };
    },
    glass: (q, pack) => fracture(q, pack),
    /** The pieces of the leaf `door` in the pose of the shut door. `part` of a vertex = [slot + piece + 1, 0, pane + 1], as in site.js. */
    leaf(q, pack) {
      const own = leaves[q.door];
      if (!own) return { meshes: [] };
      const [lo, hi] = own.box, wide = hi[0] - lo[0] > hi[2] - lo[2] ? 0 : 2, thin = 2 - wide, mid = (lo[thin] + hi[thin]) / 2;
      const frame = matrixOf({ rotation: own.quat, translation: own.at }), back = inverseOf(own.quat, own.at);
      const parts = own.parts.map((p) => {
        const m = multiply(back, p.m), pos = [], nor = [];
        for (let i = 0; i < p.pos.length; i += 3) {
          const v = place(m, p.pos[i], p.pos[i + 1], p.pos[i + 2]), n = turn(m, p.nor[i], p.nor[i + 1], p.nor[i + 2]);
          pos.push(v[wide] - lo[wide], v[1] - lo[1], v[thin] - mid);
          nor.push(n[wide], n[1], n[thin]);
        }
        return { ...p, name: `${p.name}|${p.pane}`, pos, nor };
      });
      const w = hi[wide] - lo[wide], h = hi[1] - lo[1], how = own.kind === 'balcony' ? 'glass' : own.steel ? 'steel' : 'wood';
      const meshes = breakLeaf(parts, { w, h, how, seed: q.door, dents: q.dents, side: q.side, raw: 'k16_boards|-1' });
      const shadow = { pos: [], nor: [], piece: [], idx: [] };
      const out = meshes.map(({ name, pos, nor, uv, piece, idx }) => {
        const [title, pane] = name.split('|'), P = new Float32Array(pos.length), N = new Float32Array(pos.length), first = shadow.piece.length;
        for (let i = 0; i < pos.length; i += 3) {
          const v = [0, 0, 0], n = [0, 0, 0];
          v[wide] = pos[i] + lo[wide]; v[1] = pos[i + 1] + lo[1]; v[thin] = pos[i + 2] + mid;
          n[wide] = nor[i]; n[1] = nor[i + 1]; n[thin] = nor[i + 2];
          P.set(place(frame, ...v), i);
          N.set(turn(frame, ...n), i);
        }
        if (+pane < 0) { shadow.pos.push(...P); shadow.nor.push(...N); shadow.piece.push(...piece); for (const i of idx) shadow.idx.push(first + i); }
        const part = new Float32Array(3 * piece.length);
        piece.forEach((k, i) => part.set([q.slot + k + 1, 0, +pane + 1], 3 * i));
        return { material: title, pos: pack.add(P), nor: pack.add(N), uv: pack.add(new Float32Array(uv)), idx: pack.add(new Uint32Array(idx)), part: pack.add(part), cut: pack.add(new Float32Array(piece.length).fill(vertexCode(2))) };
      });
      const part = new Float32Array(3 * shadow.piece.length);
      shadow.piece.forEach((k, i) => part.set([q.slot + k + 1, 0, 0], 3 * i));
      return { how, w, h, wide, hole: HOLE, pieces: PIECES, meshes: out,
        shadow: { pos: pack.add(new Float32Array(shadow.pos)), nor: pack.add(new Float32Array(shadow.nor)), idx: pack.add(new Uint32Array(shadow.idx)), part: pack.add(part), cut: pack.add(new Float32Array(shadow.piece.length).fill(vertexCode(2))) } };
    },
  };
  const tiles = new Map();

  return {
    insts, terrain, solids, nearest,
    setLeaves(list) { leaves = list; },
    /** @returns {ArrayBuffer} */
    ask(q) {
      const pack = createPack(), t0 = performance.now(), doc = OPS[q.op](q, pack);
      doc.breaks = broken.map(([H, f]) => H.falls.write(f, pack));
      broken = [];
      doc.ms = performance.now() - t0;
      return pack.finish(doc);
    },
  };
}
