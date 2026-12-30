/** The RGB bytes of a square RGBA picture with all its mip levels, one after the other, as the engine makes them: each level is the mean of 2 x 2. */
export function levels(rgba, side) {
  let size = 0;
  for (let s = side; s; s >>= 1) size += 3 * s * s;
  const out = new Uint8Array(size);
  for (let i = 0, k = 0; i < rgba.length; i += 4) { out[k++] = rgba[i]; out[k++] = rgba[i + 1]; out[k++] = rgba[i + 2]; }
  for (let s = side, from = 0; s > 1; s >>= 1) {
    const to = from + 3 * s * s, half = s >> 1, row = 3 * s;
    for (let y = 0; y < half; y++) for (let x = 0; x < half; x++) for (let c = 0; c < 3; c++) {
      const a = from + 2 * y * row + 6 * x + c;
      out[to + 3 * (y * half + x) + c] = (out[a] + out[a + 3] + out[a + row] + out[a + row + 3] + 2) >> 2;
    }
    from = to;
  }
  return out;
}
