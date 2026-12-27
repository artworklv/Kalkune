// The edge between the old asphalt of the site and the new grass at its measured roads. The file site_roads.glb takes whole
// triangles out of the old ground, so what is left of the old asphalt ended in teeth of 1 to 2 m (the old game has them too).
// Here the edge follows a smooth line: a field (1 = hard cover, 0 = grass) on a net, blurred, and the triangles of both
// covers near the teeth are cut where the field is 1/2.

const CELL = 0.25, BLUR = 3, REACH = 2.5, SIZE = 0.6, SCRAP = 4;      // m; cells of one box blur (three of them); m from a tooth; m: the longest side of a cut triangle; m²
const UV = { asphalt: 1 / 2.1, grass: 0.4, yard: 1 / 3, dirt: 1 / 3, tar: 0.5 };               // the textures of the ground lie flat: u = x k, v = 1 + z k

const at = (net, x, z) => {
  const fx = Math.min(net.nx - 1.001, Math.max(0, (x - net.x0) / CELL - 0.5)), fz = Math.min(net.nz - 1.001, Math.max(0, (z - net.z0) / CELL - 0.5)), i = Math.floor(fx), k = Math.floor(fz), u = fx - i, v = fz - k, o = k * net.nx + i;
  return (net.f[o] * (1 - u) + net.f[o + 1] * u) * (1 - v) + (net.f[o + net.nx] * (1 - u) + net.f[o + net.nx + 1] * u) * v;
};

/** Writes `value` in the cells whose middle is in a triangle of the mesh. */
function cover({ x0, z0, nx, nz }, { pos, idx }, value, sum, weight) {
  for (let t = 0; t < idx.length; t += 3) {
    const a = 3 * idx[t], b = 3 * idx[t + 1], c = 3 * idx[t + 2], ax = pos[a], az = pos[a + 2], bx = pos[b], bz = pos[b + 2], cx = pos[c], cz = pos[c + 2];
    const i0 = Math.max(0, Math.floor((Math.min(ax, bx, cx) - x0) / CELL)), i1 = Math.min(nx - 1, Math.floor((Math.max(ax, bx, cx) - x0) / CELL));
    const k0 = Math.max(0, Math.floor((Math.min(az, bz, cz) - z0) / CELL)), k1 = Math.min(nz - 1, Math.floor((Math.max(az, bz, cz) - z0) / CELL));
    for (let k = k0; k <= k1; k++) for (let i = i0; i <= i1; i++) {
      const x = x0 + (i + 0.5) * CELL, z = z0 + (k + 0.5) * CELL;
      const p = (bx - ax) * (z - az) - (bz - az) * (x - ax), q = (cx - bx) * (z - bz) - (cz - bz) * (x - bx), r = (ax - cx) * (z - cz) - (az - cz) * (x - cx);
      if ((p >= 0 && q >= 0 && r >= 0) || (p <= 0 && q <= 0 && r <= 0)) { sum[k * nx + i] = value; weight[k * nx + i] = 1; }
    }
  }
}

function blur(f, nx, nz) {
  const out = new Float32Array(f.length), n = 2 * BLUR + 1;
  let from = f, to = out;
  for (let pass = 0; pass < 6; pass++) {
    const [len, lines, step, next] = pass % 2 ? [nz, nx, nx, 1] : [nx, nz, 1, nx];
    for (let l = 0; l < lines; l++) {
      const o = l * next;
      let s = 0;
      for (let i = -BLUR; i < BLUR; i++) if (i >= 0) s += from[o + i * step];
      for (let i = 0; i < len; i++) {
        if (i + BLUR < len) s += from[o + (i + BLUR) * step];
        to[o + i * step] = s / n;
        if (i - BLUR >= 0) s -= from[o + (i - BLUR) * step];
      }
    }
    [from, to] = [to, from];
  }
  return from;
}

const corner = ({ pos, nor, col }, v) => {
  const w = col ? col.length / (pos.length / 3) : 0;
  return [pos[3 * v], pos[3 * v + 1], pos[3 * v + 2], nor ? nor[3 * v] : 0, nor ? nor[3 * v + 1] : 1, nor ? nor[3 * v + 2] : 0, w ? col[w * v] : 1, w ? col[w * v + 1] : 1, w ? col[w * v + 2] : 1];
};

/**
 * The meshes ({ pos, nor, col, idx } in game axes) of the ground.
 * @param {object[]} asphalt   what is left of the old one   @param {object[]} grass  the new one
 * @param {object[]} hard      the other hard covers, `soft`: the old grass: only for the field
 * @param {number[]} rect      [x0, z0, x1, z1]
 * @returns {{ asphalt: number[][][], grass: number[][][], cut: Map<object, Set<number>> }}   the new triangles (3 corners [x, y, z, normal, colour]);
 *   `cut`: the triangles of each mesh that they replace, by their place in `idx`
 */
export function smoothEdge({ asphalt, grass, hard, soft }, [x0, z0, x1, z1]) {
  const nx = Math.ceil((x1 - x0) / CELL), nz = Math.ceil((z1 - z0) / CELL), net = { x0, z0, nx, nz, f: null };
  const sum = new Float32Array(nx * nz), weight = new Float32Array(nx * nz);
  for (const [list, v] of [[soft, 0], [grass, 0], [asphalt, 1], [hard, 1]]) for (const m of list) cover(net, m, v, sum, weight);
  const s = blur(sum, nx, nz), w = blur(weight, nx, nz);
  for (let c = 0; c < s.length; c++) s[c] = w[c] > 1e-4 ? s[c] / w[c] : 0;
  net.f = s;

  // the teeth: the corners that both covers have
  const key = (pos, v) => Math.round((pos[3 * v] - x0) * 100) * 100000 + Math.round((pos[3 * v + 2] - z0) * 100), own = new Set(), teeth = new Map(), square = (i, k) => i * 10000 + k;
  for (const { pos, idx } of asphalt) for (const v of idx) own.add(key(pos, v));
  for (const { pos, idx } of grass) for (const v of idx) {
    const n = key(pos, v);
    if (!own.delete(n)) continue;
    const q = square(Math.floor(pos[3 * v] / REACH), Math.floor(pos[3 * v + 2] / REACH));
    if (!teeth.has(q)) teeth.set(q, []);
    teeth.get(q).push(pos[3 * v], pos[3 * v + 2]);
  }
  const far = (x, z) => {      // m to the nearest tooth, REACH = none near
    let d = REACH;
    const i = Math.floor(x / REACH), k = Math.floor(z / REACH);
    for (let a = i - 1; a <= i + 1; a++) for (let b = k - 1; b <= k + 1; b++) { const l = teeth.get(square(a, b)); if (l) for (let n = 0; n < l.length; n += 2) d = Math.min(d, Math.hypot(l[n] - x, l[n + 1] - z)); }
    return d;
  };
  const near = (pos, idx, t) => {      // a square with a tooth touches the box of the triangle
    const [a, b, c] = [3 * idx[t], 3 * idx[t + 1], 3 * idx[t + 2]];
    for (let i = Math.floor(Math.min(pos[a], pos[b], pos[c]) / REACH) - 1; i <= Math.floor(Math.max(pos[a], pos[b], pos[c]) / REACH) + 1; i++) for (let k = Math.floor(Math.min(pos[a + 2], pos[b + 2], pos[c + 2]) / REACH) - 1; k <= Math.floor(Math.max(pos[a + 2], pos[b + 2], pos[c + 2]) / REACH) + 1; k++) if (teeth.has(square(i, k))) return true;
    return false;
  };

  const out = { asphalt: [], grass: [], cut: new Map() }, mix = (p, q, u) => p.map((v, k) => v + (q[k] - v) * u);
  const flat = (p, q) => Math.hypot(p[0] - q[0], p[2] - q[2]);
  // the shade of the border (weather.gdshaderinc): the first of the colour = the distance to it, 0..1
  const paint = (p) => { const d = Math.min(1, Math.abs(p.f - 0.5) * 2.4), k = 1 - Math.max(0, p.far / REACH - 0.6) / 0.4; return [...p.slice(0, 6), ...[6, 7, 8].map((c) => p[c] + (d - p[c]) * k)]; };
  const put = (list, poly) => { for (let i = 2; i < poly.length; i++) list.push([poly[0], poly[i - 1], poly[i]].map(paint)); };
  const know = (p, old) => { p.far = far(p[0], p[2]); const f = at(net, p[0], p[2]); p.f = p.far < REACH ? f : old; return p; };      // far from the teeth nothing changes
  for (const [list, old] of [[asphalt, 1], [grass, 0]]) {
    for (const mesh of list) for (let t = 0; t < mesh.idx.length; t += 3) {
      if (!near(mesh.pos, mesh.idx, t)) continue;
      if (!out.cut.has(mesh)) out.cut.set(mesh, new Set());
      out.cut.get(mesh).add(t);
      const work = [[0, 1, 2].map((k) => know(corner(mesh, mesh.idx[t + k]), old))];
      while (work.length) {
        const q = work.pop(), sides = [0, 1, 2].map((k) => flat(q[k], q[(k + 1) % 3])), k = sides.indexOf(Math.max(...sides));
        if (sides[k] > SIZE && q.some((p) => p.far < REACH)) {
          const [a, b, c] = [q[k], q[(k + 1) % 3], q[(k + 2) % 3]], m = know(mix(a, b, 0.5), old);
          work.push([a, m, c], [m, b, c]);
          continue;
        }
        const parts = { asphalt: [], grass: [] };
        for (let i = 0; i < 3; i++) {
          const a = q[i], b = q[(i + 1) % 3];
          (a.f >= 0.5 ? parts.asphalt : parts.grass).push(a);
          if (a.f >= 0.5 !== b.f >= 0.5) { const m = mix(a, b, (0.5 - a.f) / (b.f - a.f)); m.f = 0.5; m.far = Math.min(a.far, b.far); parts.asphalt.push(m); parts.grass.push(m); }
        }
        put(out.asphalt, parts.asphalt);
        put(out.grass, parts.grass);
      }
    }
  }
  return out;
}

/** The mean colour of the corners of `mesh` that the meshes `others` have too. */
export function colorBeside(mesh, others) {
  const own = new Set(Array.from(mesh.idx, (v) => spot(mesh.pos, v))), sum = [0, 0, 0];
  let n = 0;
  for (const { pos, col, idx } of others) for (const v of new Set(idx)) if (own.has(spot(pos, v))) { n++; for (let c = 0; c < 3; c++) sum[c] += col[col.length / (pos.length / 3) * v + c]; }
  return sum.map((c) => c / n);
}

/** The corners of the triangles of a mesh, as smoothEdge gives them. */
export const cornersOf = (mesh) => Array.from({ length: mesh.idx.length / 3 }, (_, t) => [0, 1, 2].map((k) => corner(mesh, mesh.idx[3 * t + k])));

/** The triangles as a mesh of readFlat.js. */
export function meshOf(list, kind) {
  const n = 3 * list.length, k = UV[kind], out = { pos: new Float32Array(3 * n), nor: new Float32Array(3 * n), uv: new Float32Array(2 * n), col: new Float32Array(4 * n).fill(1), idx: Uint32Array.from({ length: n }, (_, i) => i) };
  let o = 0;
  for (const t of list) for (const p of t) {
    for (let c = 0; c < 3; c++) { out.pos[3 * o + c] = p[c]; out.nor[3 * o + c] = p[3 + c]; out.col[4 * o + c] = p[6 + c]; }
    out.uv[2 * o] = p[0] * k;
    out.uv[2 * o + 1] = 1 + p[2] * k;
    o++;
  }
  return out;
}

/** The parts of a mesh in squares of `size` m, without the triangles `cut`, with four colours. */
export function squares(mesh, size, cut, kind) {
  const by = new Map(), { pos, nor, col, idx } = mesh, w = col ? col.length / (pos.length / 3) : 0, k = UV[kind];
  for (let t = 0; t < idx.length; t += 3) {
    if (cut?.has(t)) continue;
    const key = `R${Math.floor(pos[3 * idx[t]] / size)}_${Math.floor(pos[3 * idx[t] + 2] / size)}`;
    if (!by.has(key)) by.set(key, []);
    by.get(key).push(idx[t], idx[t + 1], idx[t + 2]);
  }
  return [...by].map(([section, list]) => {
    const of = new Map(), index = Uint32Array.from(list, (v) => { if (!of.has(v)) of.set(v, of.size); return of.get(v); }), n = of.size;
    const out = { pos: new Float32Array(3 * n), nor: new Float32Array(3 * n), uv: new Float32Array(2 * n), col: new Float32Array(4 * n).fill(1), idx: index };
    for (const [v, o] of of) {
      for (let c = 0; c < 3; c++) { out.pos[3 * o + c] = pos[3 * v + c]; out.nor[3 * o + c] = nor ? nor[3 * v + c] : +(c === 1); if (w) out.col[4 * o + c] = col[w * v + c]; }
      out.uv[2 * o] = pos[3 * v] * k;
      out.uv[2 * o + 1] = 1 + pos[3 * v + 2] * k;
    }
    return { section, mesh: out };
  });
}

const spot = (pos, v) => Math.round((pos[3 * v] + 1000) * 100) * 1000000 + Math.round((pos[3 * v + 2] + 1000) * 100);

/**
 * The scraps of a new road surface at its teeth (parts of less than `most` m²) belong to the old ground.
 * @returns {[object, object, (t: number) => number]}   the mesh without them, them, and the part of the mesh that the triangle at `t` in `idx` of the scraps is in
 */
export function scraps(mesh, most = SCRAP) {
  const { pos, idx } = mesh, root = new Map(), find = (a) => { let r = a; while (root.get(r) !== r) r = root.get(r); while (root.get(a) !== r) { const n = root.get(a); root.set(a, r); a = n; } return r; };
  const keys = Float64Array.from(idx, (v) => spot(pos, v)), area = new Map();
  for (const k of keys) if (!root.has(k)) root.set(k, k);
  for (let t = 0; t < idx.length; t += 3) { root.set(find(keys[t + 1]), find(keys[t])); root.set(find(keys[t + 2]), find(keys[t])); }
  const size = (t) => { const [a, b, c] = [3 * idx[t], 3 * idx[t + 1], 3 * idx[t + 2]]; return Math.abs((pos[b] - pos[a]) * (pos[c + 2] - pos[a + 2]) - (pos[b + 2] - pos[a + 2]) * (pos[c] - pos[a])) / 2; };
  for (let t = 0; t < idx.length; t += 3) { const r = find(keys[t]); area.set(r, (area.get(r) ?? 0) + size(t)); }
  const parts = [[], []];
  for (let t = 0; t < idx.length; t += 3) parts[+(area.get(find(keys[t])) < most)].push(idx[t], idx[t + 1], idx[t + 2]);
  const [rest, small] = parts.map((list) => ({ ...mesh, idx: Uint32Array.from(list) }));
  return [rest, small, (t) => find(spot(pos, small.idx[t]))];
}

/**
 * The scraps by the ground that they touch, as Map(name -> mesh).
 * @param {[string, object][]} ground   its meshes   @param {string} other   the name for a scrap that touches none of them
 */
export function byGround([, small, part], ground, other) {
  const own = new Map(), votes = new Map(), lists = new Map();
  for (const v of small.idx) own.set(spot(small.pos, v), null);
  for (const [name, { pos, idx }] of ground) for (const v of idx) { const k = spot(pos, v); if (own.has(k)) own.set(k, name); }
  for (let t = 0; t < small.idx.length; t += 3) for (let k = 0; k < 3; k++) {
    const name = own.get(spot(small.pos, small.idx[t + k])), p = part(t);
    if (!votes.has(p)) votes.set(p, new Map());
    if (name) votes.get(p).set(name, (votes.get(p).get(name) ?? 0) + 1);
  }
  for (let t = 0; t < small.idx.length; t += 3) {
    const [name] = [...votes.get(part(t))].sort((a, b) => b[1] - a[1])[0] ?? [other];
    if (!lists.has(name)) lists.set(name, []);
    lists.get(name).push(small.idx[t], small.idx[t + 1], small.idx[t + 2]);
  }
  return new Map([...lists].map(([name, list]) => [name, { ...small, idx: Uint32Array.from(list) }]));
}
