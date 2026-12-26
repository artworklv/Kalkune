// The static noise of the weather (bakeWeather of autumn.js) for 408 x 272 m of the site, 0.25 m in a texel, as bytes RGB:
// the lawn, the leaves, the puddles. The numbers are rounded to 32 bits as in the shader of the old game: the puddles
// lie at the same places.
const X0 = -200, Z0 = -100, W = 1632, H = 1088, CELL = 0.25, F = Math.fround;
const LAYERS = [[0.07, 0], [0.11, 3], [0.17, 0]];
const fract = (v) => F(v - Math.floor(v));

function hash(x, y) {
  const a = fract(F(F(x) * F(123.34))), b = fract(F(F(y) * F(456.21)));
  const d = F(F(a * F(a + F(45.32))) + F(b * F(b + F(45.32))));
  return fract(F(F(a + d) * F(b + d)));
}

export function weatherNoise() {
  const out = new Uint8Array(W * H * 3);
  LAYERS.forEach(([scale, shift], layer) => {
    const sum = new Float32Array(W * H);
    let k = scale, move = shift, a = 0.5;
    for (let octave = 0; octave < 5; octave++) {
      // the columns and rows of this octave: the cell and the smooth part
      const axis = (n, o) => Array.from({ length: n }, (_, i) => { const p = (o + (i + 0.5) * CELL) * k + move, c = Math.floor(p), f = p - c; return [c, f * f * (3 - 2 * f)]; });
      const xs = axis(W, X0), zs = axis(H, Z0), x0 = xs[0][0], nx = xs[W - 1][0] - x0 + 2, z0 = zs[0][0], nz = zs[H - 1][0] - z0 + 2;
      const grid = new Float32Array(nx * nz);
      for (let j = 0; j < nz; j++) for (let i = 0; i < nx; i++) grid[i + nx * j] = hash(x0 + i, z0 + j);
      for (let j = 0; j < H; j++) {
        const [cz, fz] = zs[j], row = (cz - z0) * nx;
        for (let i = 0; i < W; i++) {
          const [cx, fx] = xs[i], o = row + cx - x0, p = grid[o] + (grid[o + 1] - grid[o]) * fx, q = grid[o + nx] + (grid[o + nx + 1] - grid[o + nx]) * fx;
          sum[i + W * j] += a * (p + (q - p) * fz);
        }
      }
      k *= 2.03;
      move = move * 2.03 + 7.1;
      a *= 0.5;
    }
    for (let i = 0; i < sum.length; i++) out[3 * i + layer] = Math.round(255 * sum[i]);
  });
  return out.buffer;
}
