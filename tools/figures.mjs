#!/usr/bin/env bun
// Draws game/battles/figures.webp, the pictures of the far figures (#155): 3 walks of the zombies with 8 pictures each, from the side, 64 x 128 px.
//   figures.mjs [directory of the rigs, build/rig]        needs `magick`
// Red = the light on the body, alpha = its outline. The feet stand at the lower edge, and 128 px are 2 m.
import { $ } from 'bun';
import { join } from 'node:path';

const ROOT = join(import.meta.dir, '..'), W = 64, H = 128, SIDE = 4, FRAMES = 8, WIDE = 512;      // SIDE x SIDE rays for a pixel
const WALKS = [['zombies_avg', 'Walk1', 'z_avg_suit'], ['zombies_fem', 'Walk3', 'z_fem_blouse'], ['zombies_thin', 'Walk2', 'z_thin_jaw']];
const LIGHT = [0.35, 0.85, 0.4];

function half(b) {
  const s = b & 0x8000 ? -1 : 1, e = (b >> 10) & 31, f = b & 1023;
  return s * (e ? 2 ** (e - 15) * (1 + f / 1024) : 2 ** -14 * f / 1024);
}

const rgba = new Uint8Array(WIDE * 3 * H * 4);
for (const [line, [file, walk, name]] of WALKS.entries()) {
  const bytes = await Bun.file(join(process.argv[2] ?? join(ROOT, 'build/rig'), `${file}.glb`)).arrayBuffer();
  const size = new DataView(bytes).getUint32(0, true), doc = JSON.parse(new TextDecoder().decode(new Uint8Array(bytes, 4, size))), base = (4 + size + 3) & ~3;
  const run = (Type, [at, n]) => new Type(bytes.slice(base + at, base + at + n));
  const matrices = run(Uint16Array, doc.matrices), row = 12 * doc.bones.length, [first, frames] = doc.clips[walk];
  const m = doc.meshes[name];
  const pos = run(Float32Array, m.pos), nor = run(Float32Array, m.nor), weights = run(Float32Array, m.weights), idx = run(Uint32Array, m.idx);
  const bones = m.bones[1] === pos.length / 3 * 4 ? run(Uint8Array, m.bones) : m.bones[1] === pos.length / 3 * 8 ? run(Uint16Array, m.bones) : run(Float32Array, m.bones);
  console.log(file, walk, name, idx.length / 3, 'triangles');
  for (let f = 0; f < FRAMES; f++) {
    const at = (first + Math.round(f * (frames - 1) / FRAMES)) * row, n = pos.length / 3, p = new Float32Array(3 * n), lit = new Float32Array(n);
    for (let i = 0; i < n; i++) {
      const q = [0, 0, 0], u = [0, 0, 0];
      for (let j = 0; j < 4; j++) {
        const w = weights[4 * i + j];
        if (!w) continue;
        const b = at + 12 * bones[4 * i + j];
        for (let r = 0; r < 3; r++) {
          const [x, y, z, t] = [0, 1, 2, 3].map((c) => half(matrices[b + 4 * r + c]));
          q[r] += w * (x * pos[3 * i] + y * pos[3 * i + 1] + z * pos[3 * i + 2] + t);
          u[r] += w * (x * nor[3 * i] + y * nor[3 * i + 1] + z * nor[3 * i + 2]);
        }
      }
      // from the side and a little from the front: +z is where the body goes, to the right in the picture
      const c = Math.cos(0.5), s = Math.sin(0.5);
      p.set([q[2] * c - q[0] * s, q[1], q[0] * c + q[2] * s], 3 * i);
      const len = Math.hypot(...u) || 1;
      lit[i] = 0.35 + 0.65 * Math.max(0, (u[2] * LIGHT[0] + u[1] * LIGHT[1] + u[0] * LIGHT[2]) / len);
    }
    // its middle is the middle of the picture
    let lo = Infinity, hi = -Infinity;
    for (let i = 0; i < p.length; i += 3) { lo = Math.min(lo, p[i]); hi = Math.max(hi, p[i]); }
    const w = W * SIDE, h = H * SIDE, scale = h / 2, depth = new Float32Array(w * h).fill(-1e9), light = new Float32Array(w * h);
    for (let k = 0; k < idx.length; k += 3) {
      const v = [idx[k], idx[k + 1], idx[k + 2]], X = v.map((i) => w / 2 + (p[3 * i] - (lo + hi) / 2) * scale), Y = v.map((i) => h - p[3 * i + 1] * scale);
      const full = (X[1] - X[0]) * (Y[2] - Y[0]) - (X[2] - X[0]) * (Y[1] - Y[0]);
      if (!full) continue;
      for (let y = Math.max(0, Math.floor(Math.min(...Y))); y <= Math.min(h - 1, Math.max(...Y)); y++) for (let x = Math.max(0, Math.floor(Math.min(...X))); x <= Math.min(w - 1, Math.max(...X)); x++) {
        const b = ((x - X[0]) * (Y[2] - Y[0]) - (X[2] - X[0]) * (y - Y[0])) / full, c = ((X[1] - X[0]) * (y - Y[0]) - (x - X[0]) * (Y[1] - Y[0])) / full, a = 1 - b - c;
        if (a < 0 || b < 0 || c < 0) continue;
        const z = a * p[3 * v[0] + 2] + b * p[3 * v[1] + 2] + c * p[3 * v[2] + 2];
        if (z > depth[y * w + x]) { depth[y * w + x] = z; light[y * w + x] = a * lit[v[0]] + b * lit[v[1]] + c * lit[v[2]]; }
      }
    }
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      let n = 0, sum = 0;
      for (let j = 0; j < SIDE; j++) for (let i = 0; i < SIDE; i++) {
        const o = (y * SIDE + j) * w + x * SIDE + i;
        if (depth[o] > -1e9) { n++; sum += light[o]; }
      }
      const o = 4 * ((line * H + y) * WIDE + f * W + x), v = n ? 255 * sum / n : 128;
      rgba.set([v, v, v, 255 * n / SIDE ** 2], o);
    }
  }
}
await $`magick -size ${WIDE}x${3 * H} -depth 8 rgba:- -background none -gravity north -extent ${WIDE}x${WIDE} -quality 90 -define webp:alpha-quality=90 ${join(ROOT, 'game/battles/figures.webp')} < ${Buffer.from(rgba)}`;
