// The break of a pane (glass.js of the old game): radial cracks and rings from the point of the impact, the jagged remains in the
// frame, the loose shards with their speeds. The same pane and the same point break in the same way on each client.
const SHARD_T = { glass: 0.004, stair_glass: 0.005 };
const GLITTER_AREA = 0.0003, SPLIT_AREA = 0.06, BODY_AREA = 0.003;
const SIDE = [0.55, 0.75, 0.65];      // the colour of the edge of the glass

function mulberry32(a) {
  return () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function area(poly) {
  let a = 0;
  for (let i = 0, n = poly.length; i < n; i++) { const p = poly[i], q = poly[(i + 1) % n]; a += p[0] * q[1] - q[0] * p[1]; }
  return a / 2;
}
function centroid(poly) {
  let x = 0, y = 0, a = 0;
  for (let i = 0, n = poly.length; i < n; i++) {
    const p = poly[i], q = poly[(i + 1) % n], c = p[0] * q[1] - q[0] * p[1];
    a += c;
    x += (p[0] + q[0]) * c;
    y += (p[1] + q[1]) * c;
  }
  return Math.abs(a) < 1e-12 ? [poly[0][0], poly[0][1]] : [x / (3 * a), y / (3 * a)];
}
// Sutherland-Hodgman against one half-plane: keep points with f(p) >= 0, f linear
function clipHalf(poly, f) {
  const out = [];
  for (let i = 0, n = poly.length; i < n; i++) {
    const p = poly[i], q = poly[(i + 1) % n], fp = f(p), fq = f(q);
    if (fp >= 0) out.push(p);
    if ((fp >= 0) !== (fq >= 0)) { const t = fp / (fp - fq); out.push([p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t]); }
  }
  return out;
}
function clipRect(poly, w, h) {
  let p = poly;
  for (const f of [(v) => v[0], (v) => w - v[0], (v) => v[1], (v) => h - v[1]]) {
    if (p.length < 3) return p;
    p = clipHalf(p, f);
  }
  return p;
}

/** The cells [{ poly (counterclockwise), ring0 }] of a pane w x h that is hit at (su, sv). */
export function crack(w, h, su, sv, rng) {
  const R = 10 + Math.floor(rng() * 5), th = [], diag = Math.hypot(w, h), radii = [0.018], cells = [];
  for (let i = 0; i < R; i++) th.push((2 * Math.PI * i) / R + (rng() - 0.5) * ((2 * Math.PI) / R) * 0.6);
  while (radii[radii.length - 1] <= diag) radii.push(radii[radii.length - 1] * (1.55 + rng() * 0.4));
  const grid = radii.map((r) => th.map((t) => {
    const a = t + (rng() - 0.5) * 0.18, rr = r * (1 + (rng() - 0.5) * 0.12);
    return [su + rr * Math.cos(a), sv + rr * Math.sin(a)];
  }));
  for (let i = 0; i < R; i++) {
    let p = clipRect([[su, sv], grid[0][i], grid[0][(i + 1) % R]], w, h);
    if (p.length < 3) continue;
    if (area(p) < 0) p = p.reverse();
    if (Math.abs(area(p)) >= 1e-7) cells.push({ poly: p, ring0: true });
  }
  for (let k = 1; k < radii.length; k++) for (let i = 0; i < R; i++) {
    const j = (i + 1) % R;
    let p = clipRect([grid[k - 1][i], grid[k - 1][j], grid[k][j], grid[k][i]], w, h);
    if (p.length < 3) continue;
    if (area(p) < 0) p = p.reverse();
    if (area(p) > SPLIT_AREA) {
      // one random chord through the centroid
      const c = centroid(p), a = rng() * Math.PI, nx = -Math.sin(a), ny = Math.cos(a);
      for (const s of [1, -1]) {
        const part = clipHalf(p, (v) => s * ((v[0] - c[0]) * nx + (v[1] - c[1]) * ny));
        if (part.length >= 3 && area(part) > 1e-7) cells.push({ poly: part, ring0: false });
      }
    } else if (area(p) > 1e-7) cells.push({ poly: p, ring0: false });
  }
  return cells;
}

// The corners cut off one after the other (the cells are nearly convex).
function triangles(poly) {
  const left = poly.map((_, i) => i), out = [];
  const turn = (a, b, c) => (poly[b][0] - poly[a][0]) * (poly[c][1] - poly[a][1]) - (poly[b][1] - poly[a][1]) * (poly[c][0] - poly[a][0]);
  while (left.length > 3) {
    let k = left.findIndex((b, i) => {
      const a = left[(i + left.length - 1) % left.length], c = left[(i + 1) % left.length];
      return turn(a, b, c) > 0 && !left.some((q) => q !== a && q !== b && q !== c && turn(a, b, q) >= 0 && turn(b, c, q) >= 0 && turn(c, a, q) >= 0);
    });
    if (k < 0) k = 0;
    out.push([left[(k + left.length - 1) % left.length], left[k], left[(k + 1) % left.length]]);
    left.splice(k, 1);
  }
  out.push(left);
  return out;
}

/** The glass prism of `poly` round (cx, cy) into the buffers `b`; `id` = the shard. */
function prism(b, poly, cx, cy, ht, uvOf, id) {
  const base = b.pos.length / 3, n = poly.length;
  const put = (x, y, z, nor, col, p) => { b.pos.push(x - cx, y - cy, z); b.nor.push(...nor); b.uv.push(...uvOf(...p)); b.col.push(...col, 1); b.id.push(id); };
  for (const [z, nz] of [[ht, 1], [-ht, -1]]) for (const p of poly) put(p[0], p[1], z, [0, 0, nz], [1, 1, 1], p);
  for (const [a, c, d] of triangles(poly)) b.idx.push(base + a, base + d, base + c, base + n + a, base + n + c, base + n + d);
  poly.forEach((p, i) => {
    const q = poly[(i + 1) % n], ex = q[0] - p[0], ey = q[1] - p[1], len = Math.hypot(ex, ey) || 1, s = b.pos.length / 3;
    for (const [v, z] of [[p, ht], [q, ht], [q, -ht], [p, -ht]]) put(v[0], v[1], z, [ey / len, -ex / len, 0], SIDE, v);
    b.idx.push(s, s + 1, s + 3, s + 1, s + 2, s + 3);
  });
}
const buffers = () => ({ pos: [], nor: [], uv: [], col: [], id: [], idx: [] });
const write = (b, pack) => (b.idx.length ? { pos: pack.add(Float32Array.from(b.pos)), nor: pack.add(Float32Array.from(b.nor)), uv: pack.add(Float32Array.from(b.uv)), col: pack.add(Float32Array.from(b.col)), id: pack.add(Float32Array.from(b.id)), idx: pack.add(Uint32Array.from(b.idx)) } : null);

/**
 * The break of pane `q.i`: `w`, `h` its size, `at` the point of the impact in it, `material`, `uv` [u0, u1], `dir` the way of the
 * shot and `side` (±1) in the frame of the pane, `power`, `still` (only the remains), `clear` (no shard stays in the frame).
 * Returns { stuck, loose: meshes, shards: [{ c, area, delay, glitter, v, w, hull }] } in the frame of the pane.
 */
export function fracture({ i, w, h, at, material, uv, dir, side, power, still, clear }, pack) {
  const su = Math.min(w - 0.01, Math.max(0.01, at[0])), sv = Math.min(h - 0.01, Math.max(0.01, at[1]));
  const rng = mulberry32(i * 7919 + Math.round(su * 1000) * 31 + Math.round(sv * 1000)), cells = crack(w, h, su, sv, rng), diag = Math.hypot(w, h), ht = (SHARD_T[material] ?? 0.004) / 2;
  const uvOf = (x, y) => [uv[0] + (uv[1] - uv[0]) * x / w, 1 - y / h], stuck = buffers(), loose = buffers(), shards = [];
  for (const { poly, ring0 } of cells) {
    const a = area(poly), c = centroid(poly), dist = Math.hypot(c[0] - su, c[1] - sv), border = poly.some((v) => v[0] < 0.01 || v[0] > w - 0.01 || v[1] < 0.01 || v[1] > h - 0.01);
    if (!clear && border && dist > 0.35 * diag) {
      if (still || rng() < 0.6) prism(stuck, poly, 0, 0, ht, uvOf, -1);
      else shards.push({ poly, c, area: a, dist, delay: 0.15 + rng() * 1.2, glitter: false });
      continue;
    }
    if (!still) shards.push({ poly, c, area: a, dist, delay: border && !clear ? 0.15 + rng() * 1.2 : 0, glitter: ring0 || a < GLITTER_AREA });
  }
  shards.forEach((s, id) => {
    if (!s.glitter) prism(loose, s.poly, s.c[0], s.c[1], ht, uvOf, id);
    let v = s.dist < 0.12 ? dir.map((d) => d * (4 + 2 * rng())) : dir.map((d) => d * 2.5 * Math.exp(-s.dist / 0.25));
    if (s.dist >= 0.12) v[2] += 0.3 * side;
    v = v.map((c) => (c + (rng() - 0.5) * 0.8) * power);
    if (s.delay > 0) v = [0, 0, side * 0.3 * rng()];
    s.v = v;
    s.w = [0, 1, 2].map(() => (rng() - 0.5) * 12);
    s.hull = s.area >= BODY_AREA && !s.glitter ? s.poly.flatMap(([x, y]) => [ht, -ht].map((z) => [(x - s.c[0]) * 0.92, (y - s.c[1]) * 0.92, z])) : null;
    delete s.poly;
    delete s.dist;
  });
  return { stuck: write(stuck, pack), loose: write(loose, pack), shards, half: ht };
}
