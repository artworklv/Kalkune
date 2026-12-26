// Integer hash (pcg3d), value noise and seeded random numbers: the same numbers on every client (the
// jagged edges of the holes and their liners, the shapes of the craters).

export function pcg(x, y, z) {
  x = (Math.imul(x, 1664525) + 1013904223) | 0;
  y = (Math.imul(y, 1664525) + 1013904223) | 0;
  z = (Math.imul(z, 1664525) + 1013904223) | 0;
  x = (x + Math.imul(y, z)) | 0; y = (y + Math.imul(z, x)) | 0; z = (z + Math.imul(x, y)) | 0;
  x ^= x >>> 16; y ^= y >>> 16; z ^= z >>> 16;
  x = (x + Math.imul(y, z)) | 0; y = (y + Math.imul(z, x)) | 0; z = (z + Math.imul(x, y)) | 0;
  return (x ^ y ^ z) & 65535;
}

export function valueNoise(x, y, z) {
  x += 4096; y += 4096; z += 4096;
  const ix = Math.floor(x), iy = Math.floor(y), iz = Math.floor(z);
  let fx = x - ix, fy = y - iy, fz = z - iz;
  fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); fz = fz * fz * (3 - 2 * fz);
  const l = (a, b, t) => a + (b - a) * t;
  const v = (dx, dy, dz) => pcg(ix + dx, iy + dy, iz + dz);
  return l(l(l(v(0, 0, 0), v(1, 0, 0), fx), l(v(0, 1, 0), v(1, 1, 0), fx), fy),
    l(l(v(0, 0, 1), v(1, 0, 1), fx), l(v(0, 1, 1), v(1, 1, 1), fx), fy), fz) / 65535;
}

// The edges that show: a lattice of 64 x 64 values that repeats, as the shader reads it from a texture (hole_noise2).
const N = 64;
export const LATTICE = Float32Array.from({ length: N * N }, (_, i) => pcg(i % N, Math.floor(i / N), 0) / 65535);
function lattice(x, y) {
  const ix = Math.floor(x), iy = Math.floor(y), fx = x - ix, fy = y - iy, tx = fx * fx * (3 - 2 * fx), ty = fy * fy * (3 - 2 * fy);
  const v = (i, j) => LATTICE[(((iy + j) % N) + N) % N * N + (((ix + i) % N) + N) % N];
  return (v(0, 0) * (1 - tx) + v(1, 0) * tx) * (1 - ty) + (v(0, 1) * (1 - tx) + v(1, 1) * tx) * ty;
}
const slant = (x, y, z) => lattice(x + z * 0.71, y + z * 0.43);
/** How far the drawn edge of a hole goes to and fro (m); the twin of hole_jag. */
export const edgeJag = (x, y, z) => 0.34 * (slant(x * 2.1, y * 2.1, z * 2.1) - 0.5) + 0.14 * (slant(x * 5.3 + 31, y * 5.3 + 31, z * 5.3 + 31) - 0.5);

/** The same in the old game: it decides which balconies break. */
export const jag = (x, y, z) => 0.34 * (valueNoise(x * 2.1, y * 2.1, z * 2.1) - 0.5) + 0.14 * (valueNoise(x * 5.3 + 31, y * 5.3 + 31, z * 5.3 + 31) - 0.5);

/** Seeded random numbers in [0, 1): all clients get the same sequence. */
export function rng(seed) {
  let s = seed >>> 0 || 1;
  return () => {
    s = (s + 0x6d2b79f5) | 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
