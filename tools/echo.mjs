// The measures of a sound that was recorded in a place: how it dies away and whether its tail rings.

/** The powers of the first half of the spectrum of `x` (a power of 2 long) with a Hann window. */
export function spectrum(x) {
  const n = x.length, re = new Float64Array(n), im = new Float64Array(n);
  for (let i = 0, j = 0; i < n; i++) {
    re[j] = x[i] * (0.5 - 0.5 * Math.cos(2 * Math.PI * i / n));
    let bit = n >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
  }
  for (let size = 2; size <= n; size *= 2) {
    const half = size / 2;
    for (let k = 0; k < half; k++) {
      const c = Math.cos(-2 * Math.PI * k / size), s = Math.sin(-2 * Math.PI * k / size);
      for (let a = k; a < n; a += size) {
        const b = a + half, tr = re[b] * c - im[b] * s, ti = re[b] * s + im[b] * c;
        re[b] = re[a] - tr; im[b] = im[a] - ti; re[a] += tr; im[a] += ti;
      }
    }
  }
  return Float64Array.from({ length: n / 2 }, (_, i) => re[i] ** 2 + im[i] ** 2);
}

/** One octave round `hz` of `x` (two band-pass filters in a row). */
export function octave(x, rate, hz) {
  const w = 2 * Math.PI * hz / rate, alpha = Math.sin(w) / (2 * Math.SQRT2), a0 = 1 + alpha, b = alpha / a0, a1 = -2 * Math.cos(w) / a0, a2 = (1 - alpha) / a0;
  let out = x;
  for (let pass = 0; pass < 2; pass++) {
    const from = out;
    let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
    out = new Float32Array(from.length);
    for (let i = 0; i < from.length; i++) {
      const y = b * (from[i] - x2) - a1 * y1 - a2 * y2;
      x2 = x1; x1 = from[i]; y2 = y1; y1 = y;
      out[i] = y;
    }
  }
  return out;
}

/**
 * The seconds for 60 dB of `x`, by the slope of the energy that is still to come (Schroeder) between -5 and -5 - `range` dB. `x` starts in the tail. NaN = it
 * does not fall so far.
 */
export function decay(x, rate, range = 20) {
  let sum = 0;
  const left = new Float64Array(x.length);
  for (let i = x.length - 1; i >= 0; i--) left[i] = sum += x[i] * x[i];
  let n = 0, st = 0, sl = 0, stt = 0, stl = 0, low = 0;
  for (let i = 0; i < x.length && left[i] > 0; i += 16) {
    const t = i / rate, l = 10 * Math.log10(left[i] / left[0]);
    low = l;
    if (l > -5) continue;
    if (l < -5 - range) break;
    n++; st += t; sl += l; stt += t * t; stl += t * l;
  }
  return low < -5 - range ? -60 / ((n * stl - st * sl) / (n * stt - st * st)) : NaN;
}
export const bandDecay = (x, rate, hz) => decay(octave(x, rate, hz), rate);

/**
 * How far the lines of a tail stand over the noise round them, dB: over 250 Hz to 6 kHz, the mean of the 5 % highest points of the
 * spectrum (a window of 16384, 0.34 s) against the median of 60 neighbours. Diffuse noise gives about 7, a comb more.
 */
export function lines(x, rate) {
  const n = 16384, sum = new Float64Array(n / 2);
  for (let at = 0; at + n <= x.length; at += n / 2) {
    const part = spectrum(x.subarray(at, at + n)), all = part.reduce((a, b) => a + b, 0) || 1;
    for (let i = 0; i < part.length; i++) sum[i] += part[i] / all;
  }
  const over = [];
  for (let i = Math.round(250 * n / rate); i < 6000 * n / rate; i++) {
    const near = sum.slice(Math.max(0, i - 30), i + 31).sort();
    over.push(10 * Math.log10((sum[i] + 1e-20) / (near[near.length >> 1] + 1e-20)));
  }
  over.sort((a, b) => b - a);
  const top = over.slice(0, Math.ceil(over.length / 20));
  return top.reduce((a, b) => a + b, 0) / top.length;
}

/** The level of `x`, dB. */
export function level(x) {
  let sum = 0;
  for (const v of x) sum += v * v;
  return 10 * Math.log10(sum / Math.max(1, x.length) + 1e-12);
}
