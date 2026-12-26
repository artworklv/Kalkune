// The plants for game/plants: the trees (trees.bin of the old game) as arrays for Godot, the list of the trees of the site, the
// blades of the grass, the painted reeds, the furniture (furniture.js). docs/original-agents.md, sections 2i to 2k, 2o, 2bb.
import { createPack } from './pack.js';
import { readFlat } from './readFlat.js';

const VARIANTS_LEAF = 4, FAR_CARDS = 0.34 * 1.15;      // the part of the cards that the far level draws
const inRing = (ring, x, z) => {
  let hit = false;
  ring.forEach(([ax, az], i) => {
    const [bx, bz] = ring[(i + 1) % ring.length];
    if ((az > z) !== (bz > z) && x < ax + (z - az) / (bz - az) * (bx - ax)) hit = !hit;
  });
  return hit;
};
/** Seeded random numbers in [0, 1): all clients get the same sequence (noise.js of the old game). */
function rng(seed) {
  let s = seed >>> 0 || 1;
  return () => {
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const smooth = (a, b, v) => { const t = Math.min(1, Math.max(0, (v - a) / (b - a))); return t * t * (3 - 2 * t); };
/** Triangles for Godot: front faces clockwise. */
const flip = (idx) => { const o = Uint32Array.from(idx); for (let i = 0; i < o.length; i += 3) { const b = o[i + 1]; o[i + 1] = o[i + 2]; o[i + 2] = b; } return o; };

function trees(pack, table, bin) {
  return Object.entries(table.kinds).map(([name, k]) => {
    const N = k.cards.n, src = new Float32Array(bin, k.cards.at, N * 16);
    const cards = [N, Math.ceil(FAR_CARDS * N)].map((n) => {
      const pos = new Float32Array(12 * n), nor = new Float32Array(12 * n), a = new Float32Array(16 * n), u = new Float32Array(16 * n), v = new Float32Array(16 * n), idx = new Uint32Array(6 * n);
      for (let i = 0; i < n; i++) {
        const q = src.subarray(16 * i, 16 * i + 16), code = Math.floor(q[15] / 2), shade = q[15] - 2 * code;
        for (let c = 0; c < 4; c++) {
          const o = 4 * i + c;
          pos.set(q.subarray(0, 3), 3 * o);
          nor.set(q.subarray(12, 15), 3 * o);
          a.set([q[3], q[7], q[11], shade], 4 * o);      // size, roll, the part that turns to the eye, shade
          u.set([q[4], q[5], q[6], code], 4 * o);
          v.set([q[8], q[9], q[10], (i + 0.5) / N], 4 * o);      // the rank
        }
        idx.set([0, 1, 2, 0, 2, 3].map((e) => e + 4 * i), 6 * i);
      }
      return { pos: pack.add(pos), nor: pack.add(nor), a: pack.add(a), u: pack.add(u), v: pack.add(v), idx: pack.add(idx) };
    });
    const bark = k.bark.map((b) => {
      const f = new Float32Array(bin.slice(b.v, b.v + b.nv * 48)), pos = new Float32Array(3 * b.nv), nor = new Float32Array(3 * b.nv), a = new Float32Array(4 * b.nv), dir = new Float32Array(4 * b.nv);
      for (let i = 0; i < b.nv; i++) {
        const q = f.subarray(12 * i, 12 * i + 12);
        pos.set(q.subarray(0, 3), 3 * i);
        nor.set(q.subarray(3, 6), 3 * i);
        dir.set(q.subarray(6, 9), 4 * i);
        a.set([q[9], q[10], q[11], 1 - 0.38 * smooth(0.8 * k.base, k.base, q[1])], 4 * i);      // the stem is darker under the crown
      }
      return { pos: pack.add(pos), nor: pack.add(nor), a: pack.add(a), dir: pack.add(dir), idx: pack.add(flip(new Uint32Array(bin.slice(b.i, b.i + b.ni * 4)))) };
    });
    return { name, h: k.h, r: k.crown.r, y: k.crown.y, trunk: k.trunk, b: k.imp.b, foot: k.imp.foot, tint: k.tint, cards, bark };
  });
}

// the blades of a patch of the grass (grass.js): the levels are nested parts of one list
const PATCH = 4, BLADES = [1380, 460, 138], CLUMPS = 48, CLUMP_R = 0.28;
function grass(pack) {
  const random = rng(0x6b313667), clumps = Array.from({ length: CLUMPS }, () => [random() * PATCH, random() * PATCH, random()]), wrap = (v) => ((v % PATCH) + PATCH) % PATCH;
  const blades = Array.from({ length: BLADES[0] }, (_, i) => {
    const c = clumps[Math.floor(random() * CLUMPS)], r = CLUMP_R * Math.sqrt(random()), a = random() * 2 * Math.PI;
    return { x: wrap(c[0] + r * Math.cos(a)), z: wrap(c[1] + r * Math.sin(a)), rank: i / BLADES[0], yaw: random(), clump: c[2], hash: random() };
  });
  return BLADES.map((n, level) => {
    const verts = level ? [[-1, 0], [1, 0], [0, 1]] : [[-1, 0], [1, 0], [-0.7, 0.5], [0.7, 0.5], [0, 1]], index = level ? [0, 1, 2] : [0, 1, 2, 2, 1, 3, 2, 3, 4], V = verts.length;
    const pos = new Float32Array(3 * n * V), a = new Float32Array(4 * n * V), b = new Float32Array(4 * n * V), idx = new Uint32Array(n * index.length);
    for (let i = 0; i < n; i++) {
      const q = blades[i];
      verts.forEach(([side, up], k) => {
        pos.set([q.x, up, q.z], 3 * (i * V + k));
        a.set([q.x, q.z, q.rank, q.yaw], 4 * (i * V + k));
        b.set([side, up, q.clump, q.hash], 4 * (i * V + k));
      });
      idx.set(index.map((v) => v + i * V), i * index.length);
    }
    return { pos: pack.add(pos), a: pack.add(a), b: pack.add(b), idx: pack.add(idx) };
  });
}

// ---------------------------------------------------------------- the reeds (reeds.js of the old game)
const KINDS = 3, VARIANTS = 2;
const WIDE = 0.62;                         // the width of a plane, for a height of 1
const PLANES = 3, BENDS = 3;               // planes of a clump, rows of quads of a plane
const LEAN = 0.16;                         // how far the top of a plane leans outward
const STRAW = [[0.40, 0.31, 0.16], [0.46, 0.37, 0.21], [0.34, 0.27, 0.13], [0.30, 0.29, 0.12]];
const PLUME = [0.27, 0.185, 0.12], SPIKE = [0.115, 0.062, 0.032];

/** The picture of one plane, 1 high and WIDE wide, as flat ribbons in depth order: position and colour. */
function painting(kind, seed) {
  const r = rng(seed), pos = [], col = [], index = [];
  const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t);
  let depth = 0;
  // a ribbon along `pts` ([x, y]) with the half widths `w`: a lit and a shaded half with a bright vein, as a leaf that
  // is folded along its middle
  const ribbon = (pts, w, c0, c1, dark = 1) => {
    depth += 0.001;
    const rows = pts.map(([x, y], i) => {
      const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
      const n = [(b[1] - a[1]) / l * w[i], -(b[0] - a[0]) / l * w[i]], k = i / (pts.length - 1);
      const c = mix(c0, c1, k).map((v) => v * dark * (0.86 + 0.28 * r()));
      const at = (q, tone) => { pos.push(x + n[0] * q, y + n[1] * q, depth); col.push(c[0] * tone, c[1] * tone, c[2] * tone); return pos.length / 3 - 1; };
      return [at(-1, 0.72), at(-0.12, 0.86), at(0.05, 1.22), at(0.2, 1.05), at(1, 0.94)];
    });
    for (let i = 0; i + 1 < rows.length; i++) for (let q = 0; q < 4; q++) index.push(rows[i][q], rows[i][q + 1], rows[i + 1][q + 1], rows[i][q], rows[i + 1][q + 1], rows[i + 1][q]);
  };
  const curve = (n, fn) => Array.from({ length: n + 1 }, (_, i) => fn(i / n));
  const half = WIDE / 2 - 0.03, inside = (x) => Math.max(-half, Math.min(half, x));
  const back = kind === 2 ? 40 : 7, front = kind === 2 ? 34 : kind === 1 ? 10 : 6;
  for (let s = 0; s < back + front; s++) {
    // the stalks behind are darker: depth in one plane
    const near = s >= back, dark = near ? 1 : 0.55 + 0.3 * (s / back);
    const x0 = (r() * 2 - 1) * half * (kind === 2 ? 0.55 : 0.5), lean = (r() - 0.5) * (kind === 2 ? 0.55 : 0.14) + x0 * (kind === 2 ? 0.75 : 0.3);
    const h = kind === 2 ? 0.3 + 0.62 * r() : (near ? 0.55 : 0.66) + 0.26 * r();
    const base = STRAW[Math.floor(r() * STRAW.length)], green = [0.16, 0.20, 0.06];
    const tone = mix(base, green, r() < (kind === 0 ? 0.25 : 0.55) ? 0.25 + 0.5 * r() : 0.05);
    const at = (t) => [inside(x0 + lean * t * t * h), h * t];
    if (kind === 2 || (kind === 1 && s % 3 !== 0)) {
      // the blades of the sedge, the long leaves of the cattail: some are broken over
      const broken = r() < 0.3, f = 0.55 + 0.25 * r(), dir = lean < 0 ? -1 : 1, w = kind === 2 ? 0.0034 : 0.0078;
      ribbon(curve(9, (t) => {
        const [x, y] = at(broken ? Math.min(t, f) : t);
        const o = broken ? Math.max(0, t - f) : 0;
        return [inside(x + dir * o * 0.42 * h), y - o * o * 1.5 * h + o * 0.12 * h];
      }), curve(9, (t) => w * (0.75 + 0.6 * Math.sin(Math.PI * Math.min(1, t * 1.1))) * (1 - t ** 5) + 0.0006), mix(tone, [0.16, 0.13, 0.07], 0.35), mix(tone, [0.50, 0.40, 0.22], 0.65), dark);
      continue;
    }
    ribbon(curve(8, at), curve(8, (t) => (kind === 1 ? 0.0052 : 0.0036) * (1 - 0.55 * t)), mix(tone, [0.15, 0.12, 0.06], 0.3), mix(tone, [0.44, 0.35, 0.19], 0.4), dark);
    if (kind === 1) {
      const p = at(0.8), q = at(0.95), e = at(1.05);
      ribbon([p, [p[0], p[1] + 0.006], [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2], [q[0], q[1] - 0.006], q, e], [0.004, 0.0135, 0.0145, 0.0135, 0.003, 0.0012], SPIKE, SPIKE, dark);
      continue;
    }
    // reed: alternate narrow leaves, stiff or hanging, and a plume: a bundle of fine threads that nods to one side
    const leaves = 4 + Math.floor(r() * 3);
    for (let k = 0; k < leaves; k++) {
      const t = 0.2 + 0.66 * (k + r() * 0.7) / leaves, p = at(t), dir = (k + s) % 2 ? 1 : -1, hang = 0.35 + 1.2 * r();
      const len = Math.min((0.13 + 0.11 * r()) * (1.1 - 0.35 * t), (half - dir * p[0]) / 0.72);
      if (len < 0.04) continue;
      ribbon(curve(8, (u) => [p[0] + dir * len * u * (0.95 - 0.25 * u), p[1] + len * (0.85 * u - hang * u * u)]),
        curve(8, (u) => 0.0058 * Math.sin(Math.PI * Math.min(1, 0.25 + 0.75 * u)) ** 0.7 * (1 - u ** 3) + 0.0004), tone, mix(tone, [0.50, 0.40, 0.23], 0.55), dark * (0.85 + 0.25 * r()));
    }
    if (r() < (near ? 0.85 : 0.5)) {
      const tip = at(1), dir = r() < 0.75 ? 1 : -1, len = 0.10 + 0.05 * r(), nod = dir * (0.2 + 0.5 * r());
      const axis = (t) => [tip[0] + nod * len * t * t, tip[1] - 0.02 + len * t * (1 - 0.22 * t)];
      for (let k = 0; k < 70; k++) {
        const t = r() ** 0.85, p = axis(t), l = (0.040 - 0.018 * t) * (0.6 + 0.7 * r()), o = (r() - 0.32) * dir * 0.75;
        ribbon(curve(3, (u) => [inside(p[0] + o * l * u * (1 + 0.5 * u)), p[1] + l * (0.95 * u - 0.55 * Math.abs(o) * u * u)]), [0.0007, 0.0017, 0.0014, 0.0003],
          mix(PLUME, STRAW[2], r() * 0.35), mix(PLUME, STRAW[1], 0.3 + 0.5 * r()), dark * (0.8 + 0.35 * r()));
      }
    }
  }
  return { pos, col, index };
}

/** A clump, 1 high: PLANES crossed planes that lean outward and curve; uv of the picture; the colour is the darker root. */
function clump() {
  const pos = [], nor = [], uv = [], col = [], index = [];
  for (let q = 0; q < PLANES; q++) {
    const a = (q * Math.PI) / PLANES + 0.2 * q, c = Math.cos(a), s = Math.sin(a), side = q % 2 ? -1 : 1, b = pos.length / 3;
    for (let i = 0; i <= BENDS; i++) {
      const t = i / BENDS, out = side * (0.05 + LEAN * t * t);      // across the plane
      for (const e of [-1, 1]) {
        const x = e * WIDE / 2 * (0.88 + 0.2 * t);
        pos.push(x * c - out * s, t, x * s + out * c);
        nor.push(e * 0.3 * c - side * 0.2 * s, 1, e * 0.3 * s + side * 0.2 * c);
        uv.push(q === 1 ? 0.5 - e / 2 : 0.5 + e / 2, t);
        const dark = 0.42 + 0.58 * Math.min(1, t * 1.7);
        col.push(dark, dark, dark);
      }
      if (i) index.push(b + 2 * i - 2, b + 2 * i - 1, b + 2 * i + 1, b + 2 * i - 2, b + 2 * i + 1, b + 2 * i);
    }
  }
  return { pos, nor, uv, col, index };
}


function reeds(pack) {
  const pictures = [];
  for (let k = 0; k < KINDS; k++) for (let v = 0; v < VARIANTS; v++) {
    const g = painting(k, 1601 + k * 31 + v * 7), col = new Float32Array(g.col.length / 3 * 4).fill(1);
    for (let i = 0; i < g.col.length / 3; i++) for (let c = 0; c < 3; c++) col[4 * i + c] = 1.055 * Math.max(0, g.col[3 * i + c]) ** (1 / 2.4) - 0.055;      // sRGB
    pictures.push({ pos: pack.add(Float32Array.from(g.pos)), col: pack.add(col), idx: pack.add(Uint32Array.from(g.index)) });
  }
  const c = clump(), col = new Float32Array(c.pos.length / 3 * 4).fill(1);
  for (let i = 0; i < c.pos.length / 3; i++) col[4 * i] = c.col[3 * i];
  return { pictures, wide: WIDE, clump: { pos: pack.add(Float32Array.from(c.pos)), nor: pack.add(Float32Array.from(c.nor)), uv: pack.add(Float32Array.from(c.uv)), col: pack.add(col), idx: pack.add(Uint32Array.from(c.index)) } };
}

// ---------------------------------------------------------------- the furniture (furniture.js of the old game)
function facing({ house, flat, face: [axis, sign] }) {
  const x = axis === 0 ? sign : 0, z = axis === 1 ? sign : 0;
  if (house === '12') return Math.atan2(x, z) - 140 * Math.PI / 180;
  if (house === '14' || house === '18') return Math.atan2(z, x);
  return Math.atan2('CD'.includes(flat[0]) ? -x : x, z);
}
async function furniture(pack, file, list, k20) {
  const { doc, primitive } = await readFlat(file), shapes = {};
  for (const n of doc.nodes) {
    if (n.mesh === undefined) continue;
    const p = primitive(doc.meshes[n.mesh].primitives[0]), nor = new Float32Array(p.pos.length), lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
    for (let i = 0; i < p.pos.length; i++) { lo[i % 3] = Math.min(lo[i % 3], p.pos[i]); hi[i % 3] = Math.max(hi[i % 3], p.pos[i]); }
    for (let t = 0; t < p.idx.length; t += 3) {      // the file has no normals; its triangles are clockwise here
      const [a, b, c] = [p.idx[t], p.idx[t + 2], p.idx[t + 1]].map((v) => p.pos.subarray(3 * v, 3 * v + 3)), u = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], w = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
      const f = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]];
      for (let k = 0; k < 3; k++) for (let e = 0; e < 3; e++) nor[3 * p.idx[t + k] + e] += f[e];
    }
    const col = p.col ?? new Float32Array(p.pos.length / 3 * 4).fill(1);
    for (let i = 0; i < col.length; i++) if (i % 4 < 3) col[i] = 1.055 * Math.max(0, col[i]) ** (1 / 2.4) - 0.055;
    shapes[n.name] = { pos: pack.add(p.pos), nor: pack.add(nor), col: pack.add(col), idx: pack.add(p.idx), size: hi.map((v, i) => v - lo[i]) };
  }
  const c = Math.cos(k20.yaw), s = Math.sin(k20.yaw);
  const places = list.map((item) => {
    let [x, y, z] = item.xyz, yaw = facing(item);
    if (item.house === '20') { [x, z] = [k20.x + x * c + z * s, k20.z - x * s + z * c]; y += k20.y; yaw += k20.yaw; }
    return { shape: item.shape, at: [x, y, z], yaw, scale: item.scale, house: item.house, soft: item.shape === 'chair' };
  });
  return { shapes, places };
}

/** @param {(name: string) => Promise<ArrayBuffer>} read a file of the models */
export async function buildPlants(read) {
  const json = async (n) => JSON.parse(new TextDecoder().decode(await read(n)));
  const [meta, kv, table, bin, roads, chairs, layout] = await Promise.all([json('k16_meta.json'), json('kvartal.json'), json('trees/trees.json'), read('trees/trees.bin'), read('site_roads.glb'), read('furniture.glb'), json('furniture.json')]);
  const pack = createPack(), kinds = meta.trees.kinds;
  // the yards: the trees of the laser scan in place of the random trees of the site; no tree on the new roads
  const all = [...meta.trees.list.filter(([, x, , z]) => !kv.trees.clear.some((r) => inRing(r, x, z))), ...kv.trees.list.map(([name, ...row]) => [kinds.indexOf(name), ...row])];
  const extras = (await readFlat(roads)).doc.nodes.find((n) => n.name === 'detail_extras')?.extras;
  const clear = extras?.json ? JSON.parse(extras.json).clear ?? [] : [];
  const list = all.filter(([, x, , z]) => !clear.some((r) => x > r[0] && x < r[2] && z > r[1] && z < r[3]));
  const models = trees(pack, table, bin), byName = new Map(models.map((m) => [m.name, m]));
  return pack.finish({ kinds: kinds.map((n) => byName.get(n)), list, grass: grass(pack), reeds: reeds(pack), furniture: await furniture(pack, chairs, layout.placements, meta.k20) });
}
