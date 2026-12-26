// The hole field of one house: 2 channels of distances in a box of cells, in the frame of the house. Channel 0 = the union of
// the hole spheres, channel 1 = the broken-off balconies (metres, 1 = far). The layers lie across y, one layer of the texture
// of the shader for each, so that a hole changes only some layers.
export class HoleField {
  constructor({ min, n, cell = 0.25 }) {
    this.cell = cell;
    [this.x0, this.y0, this.z0] = min;
    [this.nx, this.ny, this.nz] = n;
    this.layer = this.nx * this.nz * 2;
    this.data = null;
    this.count = this.boxes = 0;
    this.lo = Infinity;      // the layers that changed since `take`
    this.hi = -1;
  }

  write(ch, lo, hi, dist) {
    this.data ??= new Uint8Array(this.layer * this.ny).fill(255);
    const { cell, nx, ny, nz, x0, y0, z0, data } = this;
    const from = (c, m) => Math.max(0, Math.floor((c - 1 - m) / cell)), to = (c, m, n) => Math.min(n - 1, Math.ceil((c + 1 - m) / cell));
    const j0 = from(lo[1], y0), j1 = to(hi[1], y0, ny), k0 = from(lo[2], z0), k1 = to(hi[2], z0, nz), i0 = from(lo[0], x0), i1 = to(hi[0], x0, nx);
    for (let j = j0; j <= j1; j++) {
      const y = y0 + (j + 0.5) * cell;
      for (let k = k0; k <= k1; k++) {
        const z = z0 + (k + 0.5) * cell;
        for (let i = i0, a = this.layer * j + 2 * (nx * k + i0) + ch; i <= i1; i++, a += 2) {
          const v = Math.round((Math.min(1, Math.max(-1, dist(x0 + (i + 0.5) * cell, y, z))) + 1) * 127.5);
          if (v < data[a]) data[a] = v;
        }
      }
    }
    if (i0 > i1 || k0 > k1 || j0 > j1) return;
    this.lo = Math.min(this.lo, j0);
    this.hi = Math.max(this.hi, j1);
  }

  add(x, y, z, r) {
    this.write(0, [x - r, y - r, z - r], [x + r, y + r, z + r], (a, b, c) => Math.hypot(a - x, b - y, c - z) - r);
    this.count++;
  }

  /** The box lo..hi: exact signed distances, so that flat faces stay flat after the filter. */
  addBox(lo, hi) {
    this.write(1, lo, hi, (x, y, z) => {
      const dx = Math.max(lo[0] - x, x - hi[0]), dy = Math.max(lo[1] - y, y - hi[1]), dz = Math.max(lo[2] - z, z - hi[2]);
      return Math.hypot(Math.max(dx, 0), Math.max(dy, 0), Math.max(dz, 0)) + Math.min(Math.max(dx, dy, dz), 0);
    });
    this.boxes++;
  }

  clear() {
    this.data?.fill(255);
    this.count = this.boxes = 0;
    this.lo = Infinity;
    this.hi = -1;
  }

  /** The layers that changed: { from, bytes } or null. */
  take() {
    if (this.hi < 0) return null;
    const out = { from: this.lo, bytes: this.data.subarray(this.layer * this.lo, this.layer * (this.hi + 1)) };
    this.lo = Infinity;
    this.hi = -1;
    return out;
  }

  /** Channel `ch` in metres, trilinear as in the shader; 1 outside the box. */
  read(ch, x, y, z) {
    const { nx, ny, nz, cell, data } = this;
    if (!data) return 1;
    const gx = (x - this.x0) / cell, gy = (y - this.y0) / cell, gz = (z - this.z0) / cell;
    if (gx < 0 || gx > nx || gy < 0 || gy > ny || gz < 0 || gz > nz) return 1;
    const fx = Math.min(nx - 1.001, Math.max(0, gx - 0.5)), fy = Math.min(ny - 1.001, Math.max(0, gy - 0.5)), fz = Math.min(nz - 1.001, Math.max(0, gz - 0.5));
    const i = Math.floor(fx), j = Math.floor(fy), k = Math.floor(fz), tx = fx - i, ty = fy - j, tz = fz - k;
    const a = this.layer * j + 2 * (nx * k + i) + ch, sz = 2 * nx, sy = this.layer, l = (p, q, t) => p + (q - p) * t;
    const v = l(l(l(data[a], data[a + 2], tx), l(data[a + sy], data[a + sy + 2], tx), ty), l(l(data[a + sz], data[a + sz + 2], tx), l(data[a + sz + sy], data[a + sz + sy + 2], tx), ty), tz);
    return v / 127.5 - 1;
  }
}
