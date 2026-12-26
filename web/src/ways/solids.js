// The solid world round the player as triangles in cells of 1 m, for the search of the ways: short rays and small capsules.
// A body of the game (a part of a house, a tile, a tree) comes and goes as a whole.
const CELL = 1, SKIP = 1e-9;
const key = (i, k) => (i + 32768) * 65536 + (k + 32768);

export function createSolids() {
  const cells = new Map(), bodies = new Map();
  let stamp = 0;

  const each = (b, fn) => { for (let i = Math.floor(b[0] / CELL); i <= Math.floor(b[2] / CELL); i++) for (let k = Math.floor(b[1] / CELL); k <= Math.floor(b[3] / CELL); k++) fn(key(i, k)); };
  /** The triangle (9 numbers from `o`) reaches the cell square: the axis test of its shadow on the ground. */
  function touches(f, o, x0, z0) {
    const x1 = x0 + CELL, z1 = z0 + CELL;
    for (let e = 0; e < 3; e++) {
      const a = o + 3 * e, b = o + 3 * ((e + 1) % 3), c = o + 3 * ((e + 2) % 3);
      const nx = f[b + 2] - f[a + 2], nz = f[a] - f[b], d = nx * f[a] + nz * f[a + 2], side = nx * f[c] + nz * f[c + 2] - d;
      if (Math.abs(side) < SKIP) continue;
      const s = Math.sign(side), far = s * (nx * (s * nx > 0 ? x1 : x0) + nz * (s * nz > 0 ? z1 : z0) - d);
      if (far < -1e-6) return false;
    }
    return true;
  }

  /** The triangles whose cells the box touches, each once. */
  function near(x0, z0, x1, z1, fn) {
    stamp++;
    for (let i = Math.floor(x0 / CELL); i <= Math.floor(x1 / CELL); i++) for (let k = Math.floor(z0 / CELL); k <= Math.floor(z1 / CELL); k++) {
      const list = cells.get(key(i, k));
      if (list) for (const t of list) if (t.stamp !== stamp) { t.stamp = stamp; fn(t); }
    }
  }

  // ---- a capsule (upright: a = the lower centre, b = the upper one) against one triangle, as Octree of three.js
  const pt = [0, 0, 0], hit = { x: 0, y: 0, z: 0, depth: 0 };
  function inside(f, x, y, z) {
    const v0x = f[6] - f[0], v0y = f[7] - f[1], v0z = f[8] - f[2], v1x = f[3] - f[0], v1y = f[4] - f[1], v1z = f[5] - f[2], v2x = x - f[0], v2y = y - f[1], v2z = z - f[2];
    const d00 = v0x * v0x + v0y * v0y + v0z * v0z, d01 = v0x * v1x + v0y * v1y + v0z * v1z, d02 = v0x * v2x + v0y * v2y + v0z * v2z;
    const d11 = v1x * v1x + v1y * v1y + v1z * v1z, d12 = v1x * v2x + v1y * v2y + v1z * v2z, den = d00 * d11 - d01 * d01;
    if (den === 0) return false;
    const u = (d11 * d02 - d01 * d12) / den, v = (d00 * d12 - d01 * d02) / den;
    return u >= 0 && v >= 0 && u + v <= 1;
  }
  function capsuleTriangle(c, r, t) {
    const { f, n } = t;
    const plane = n[0] * f[0] + n[1] * f[1] + n[2] * f[2];
    const d1 = n[0] * c[0] + n[1] * c[1] + n[2] * c[2] - plane - r, d2 = n[0] * c[0] + n[1] * c[3] + n[2] * c[2] - plane - r;
    if ((d1 > 0 && d2 > 0) || (d1 < -r && d2 < -r)) return false;
    const k = Math.abs(d1 / (Math.abs(d1) + Math.abs(d2))), y = c[1] + (c[3] - c[1]) * k;
    if (inside(f, c[0], y, c[2])) {
      hit.x = n[0]; hit.y = n[1]; hit.z = n[2]; hit.depth = Math.abs(Math.min(d1, d2));
      return true;
    }
    for (let e = 0; e < 3; e++) {
      const a = 3 * e, b = 3 * ((e + 1) % 3);
      const at = nearest(c[0], c[1], c[2], c[3], f[a], f[a + 1], f[a + 2], f[b], f[b + 1], f[b + 2]);
      const x = c[0] - pt[0], h = at - pt[1], z = c[2] - pt[2], d = Math.hypot(x, h, z);
      if (d < r) {
        hit.x = x / (d || 1); hit.y = h / (d || 1); hit.z = z / (d || 1); hit.depth = r - d;
        return true;
      }
    }
    return false;
  }
  /** The nearest points of the upright line (x, y0..y1, z) and of an edge: the height on the first, `pt` on the edge. */
  function nearest(x, y0, z, y1, ax, ay, az, bx, by, bz) {
    const h = y1 - y0, ex = bx - ax, ey = by - ay, ez = bz - az, wx = x - ax, wy = y0 - ay, wz = z - az;
    const a = h * h, b = h * ey, c = ex * ex + ey * ey + ez * ez, d = h * wy, e = ex * wx + ey * wy + ez * wz, den = a * c - b * b;
    let s = den > SKIP ? Math.min(1, Math.max(0, (b * e - c * d) / den)) : 0, t = c > SKIP ? (b * s + e) / c : 0;
    if (t < 0) { t = 0; s = a > SKIP ? Math.min(1, Math.max(0, -d / a)) : 0; } else if (t > 1) { t = 1; s = a > SKIP ? Math.min(1, Math.max(0, (b - d) / a)) : 0; }
    pt[0] = ax + ex * t; pt[1] = ay + ey * t; pt[2] = az + ez * t;
    return y0 + h * s;
  }

  return {
    has: (id) => bodies.has(id),
    /** The triangles of a body: 9 numbers each. Returns the box [x0, z0, x1, z1] of the body, null = it is empty. */
    add(id, faces) {
      this.drop(id);
      const box = [Infinity, Infinity, -Infinity, -Infinity], own = new Set();
      for (let o = 0; o + 9 <= faces.length; o += 9) {
        const f = faces.subarray(o, o + 9), ux = f[3] - f[0], uy = f[4] - f[1], uz = f[5] - f[2], vx = f[6] - f[0], vy = f[7] - f[1], vz = f[8] - f[2];
        const n = [uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx], l = Math.hypot(...n);
        if (l < 1e-10) continue;
        const t = { f, n: n.map((x) => -x / l), y0: Math.min(f[1], f[4], f[7]), y1: Math.max(f[1], f[4], f[7]), stamp: 0 };      // clockwise faces
        const b = [Math.min(f[0], f[3], f[6]), Math.min(f[2], f[5], f[8]), Math.max(f[0], f[3], f[6]), Math.max(f[2], f[5], f[8])];
        box[0] = Math.min(box[0], b[0]); box[1] = Math.min(box[1], b[1]); box[2] = Math.max(box[2], b[2]); box[3] = Math.max(box[3], b[3]);
        for (let i = Math.floor(b[0] / CELL); i <= Math.floor(b[2] / CELL); i++) for (let k = Math.floor(b[1] / CELL); k <= Math.floor(b[3] / CELL); k++) {
          if (!touches(faces, o, i * CELL, k * CELL)) continue;
          const c = key(i, k);
          let list = cells.get(c);
          if (!list) cells.set(c, list = []);
          list.push(t);
          own.add(c);
        }
        (this.owner ??= new WeakMap()).set(t, id);
      }
      if (box[0] === Infinity) return null;
      bodies.set(id, { box, own });
      return box;
    },
    drop(id) {
      const b = bodies.get(id);
      if (!b) return null;
      bodies.delete(id);
      for (const c of b.own) {
        const left = cells.get(c).filter((t) => this.owner.get(t) !== id);
        if (left.length) cells.set(c, left);
        else cells.delete(c);
      }
      return b.box;
    },
    /** The m to the first triangle from (x, y, z) along (dx, dy, dz), at most `max`; both sides count. */
    ray(x, y, z, dx, dy, dz, max) {
      let best = max;
      const ex = x + dx * max, ey = y + dy * max, ez = z + dz * max, lo = Math.min(y, ey) - 1e-3, hi = Math.max(y, ey) + 1e-3;
      near(Math.min(x, ex), Math.min(z, ez), Math.max(x, ex), Math.max(z, ez), ({ f, y0, y1 }) => {
        if (y0 > hi || y1 < lo) return;
        const e1x = f[3] - f[0], e1y = f[4] - f[1], e1z = f[5] - f[2], e2x = f[6] - f[0], e2y = f[7] - f[1], e2z = f[8] - f[2];
        const px = dy * e2z - dz * e2y, py = dz * e2x - dx * e2z, pz = dx * e2y - dy * e2x, det = e1x * px + e1y * py + e1z * pz;
        if (Math.abs(det) < 1e-12) return;
        const tx = x - f[0], ty = y - f[1], tz = z - f[2], u = (tx * px + ty * py + tz * pz) / det;
        if (u < 0 || u > 1) return;
        const qx = ty * e1z - tz * e1y, qy = tz * e1x - tx * e1z, qz = tx * e1y - ty * e1x, v = (dx * qx + dy * qy + dz * qz) / det;
        if (v < 0 || u + v > 1) return;
        const d = (e2x * qx + e2y * qy + e2z * qz) / det;
        if (d >= 0 && d < best) best = d;
      });
      return best;
    },
    /** The push of an upright capsule out of the world: { x, y, z, depth } or null. */
    capsule(x, y0, y1, z, r) {
      const c = [x, y0, z, y1];
      let any = false;
      near(x - r, z - r, x + r, z + r, (t) => {
        if (t.y0 > c[3] + r || t.y1 < c[1] - r || !capsuleTriangle(c, r, t)) return;
        any = true;
        c[0] += hit.x * hit.depth; c[1] += hit.y * hit.depth; c[3] += hit.y * hit.depth; c[2] += hit.z * hit.depth;
      });
      if (!any) return null;
      const px = c[0] - x, py = c[1] - y0, pz = c[2] - z, depth = Math.hypot(px, py, pz);
      return { x: px / (depth || 1), y: py / (depth || 1), z: pz / (depth || 1), depth };
    },
    stats: () => ({ bodies: bodies.size, cells: cells.size }),
  };
}
