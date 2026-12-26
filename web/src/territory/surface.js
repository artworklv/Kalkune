// Meshes as the buffers of a surface of Godot 4.7 (RenderingServer.mesh_add_surface): the page only copies them to the GPU.
// game/tests/test_territory.gd compares this layout with that of the engine.
//   vertex: [x y z] of all vertices, then [normal, tangent] as octahedra of 16 bits
//   attribute: colour (4 × 8 bits), uv, [uv2,] custom0 (2 or 4 floats)
const VERSION = 2 ** 35, VERTEX = 1, NORMAL = 2, TANGENT = 4, COLOR = 8, UV = 16, UV2 = 32, CUSTOM0 = 64, INDEX = 4096;
const FLOATS = { 2: 5, 4: 7 };                  // ArrayCustomFormat: RG_FLOAT, RGBA_FLOAT
const PIECE = 30000;                            // vertices: a larger mesh is parted into squares, which the camera skips one by one

const oct = (v) => Math.min(65535, Math.max(0, Math.trunc(v * 65535)));
function writeNormal(out, at, x, y, z) {
  const l = Math.abs(x) + Math.abs(y) + Math.abs(z) || 1;
  let u = x / l, v = y / l;
  if (z < 0) { const a = (1 - Math.abs(v)) * (u >= 0 ? 1 : -1); v = (1 - Math.abs(u)) * (v >= 0 ? 1 : -1); u = a; }
  out[at] = oct(u * 0.5 + 0.5);
  out[at + 1] = oct(v * 0.5 + 0.5);
  out[at + 2] = 0;                              // the shader makes its tangents from the uv
  out[at + 3] = 49151;
}

/**
 * @param {{pos, nor, uv, col, idx, uv2?}[]} meshes   glTF winding (turned here: Godot has its front faces clockwise)
 * @param {(m: object, v: number, out: Float32Array, at: number) => void} custom   writes the `width` numbers of a vertex
 * @returns {object[]} the pieces: { v, a, i, vertices, indices, format, box }
 */
export function surfaces(meshes, custom, { width = 2, uv2 = false, pieces = true } = {}) {
  let used = 0;
  const box = [Infinity, Infinity, -Infinity, -Infinity];
  for (const m of meshes) {
    if (!m.idx.length) continue;
    used += Math.min(m.pos.length / 3, m.idx.length);
    for (let k = 0; k < m.pos.length; k += 3) {
      box[0] = Math.min(box[0], m.pos[k]); box[1] = Math.min(box[1], m.pos[k + 2]);
      box[2] = Math.max(box[2], m.pos[k]); box[3] = Math.max(box[3], m.pos[k + 2]);
    }
  }
  if (!used) return [];
  const n = pieces ? Math.min(4, Math.ceil(Math.sqrt(used / PIECE))) : 1, sx = (box[2] - box[0]) / n || 1, sz = (box[3] - box[1]) / n || 1;
  const parts = Array.from({ length: n * n }, () => ({ from: [], idx: [], count: 0 }));      // `from` = [mesh, its vertices]
  for (const m of meshes) {
    const { pos, idx } = m, seen = parts.map(() => null);
    for (let t = 0; t < idx.length; t += 3) {
      let p = 0;
      if (n > 1) {
        const x = (pos[3 * idx[t]] + pos[3 * idx[t + 1]] + pos[3 * idx[t + 2]]) / 3, z = (pos[3 * idx[t] + 2] + pos[3 * idx[t + 1] + 2] + pos[3 * idx[t + 2] + 2]) / 3;
        p = Math.min(n - 1, Math.floor((x - box[0]) / sx)) * n + Math.min(n - 1, Math.floor((z - box[1]) / sz));
      }
      const part = parts[p];
      if (!seen[p]) { seen[p] = new Int32Array(pos.length / 3).fill(-1); part.from.push([m, []]); }
      const own = part.from[part.from.length - 1][1], map = seen[p];
      for (const k of [0, 2, 1]) {
        const v = idx[t + k];
        if (map[v] < 0) { map[v] = part.count++; own.push(v); }
        part.idx.push(map[v]);
      }
    }
  }
  return parts.filter((p) => p.count).map((p) => write(p, custom, width, uv2));
}

function write({ from, idx, count }, custom, width, uv2) {
  const stride = 4 + 8 + (uv2 ? 8 : 0) + 4 * width, vertex = new ArrayBuffer(count * 20), attribute = new ArrayBuffer(count * stride);
  const pos = new Float32Array(vertex, 0, 3 * count), nor = new Uint16Array(vertex, 12 * count), col = new Uint8Array(attribute), num = new Float32Array(attribute);
  const box = [Infinity, Infinity, Infinity, -Infinity, -Infinity, -Infinity];
  let o = 0;
  for (const [m, list] of from) {
    for (const v of list) {
      for (let k = 0; k < 3; k++) {
        const c = m.pos[3 * v + k];
        pos[3 * o + k] = c;
        if (c < box[k]) box[k] = c;
        if (c > box[k + 3]) box[k + 3] = c;
      }
      if (m.nor) writeNormal(nor, 4 * o, m.nor[3 * v], m.nor[3 * v + 1], m.nor[3 * v + 2]); else writeNormal(nor, 4 * o, 0, 1, 0);
      const a = o * stride, f = a / 4;
      const w = m.col ? m.col.length / (m.pos.length / 3) : 0;
      for (let k = 0; k < 4; k++) col[a + k] = k < w ? Math.round(255 * Math.min(1, Math.max(0, m.col[w * v + k]))) : 255;
      if (m.uv) { num[f + 1] = m.uv[2 * v]; num[f + 2] = m.uv[2 * v + 1]; }
      if (uv2 && m.uv1) { num[f + 3] = m.uv1[2 * v]; num[f + 4] = m.uv1[2 * v + 1]; }
      custom(m, v, num, f + (uv2 ? 5 : 3));
      o++;
    }
  }
  return {
    v: new Uint8Array(vertex), a: new Uint8Array(attribute), i: count <= 65536 ? Uint16Array.from(idx) : Uint32Array.from(idx), vertices: count, indices: idx.length,
    format: VERSION + VERTEX + NORMAL + TANGENT + COLOR + UV + (uv2 ? UV2 : 0) + CUSTOM0 + INDEX + FLOATS[width] * 8192, box,
  };
}

/** The normals of a mesh without them, from its triangles. */
export function normals({ pos, idx }) {
  const nor = new Float32Array(pos.length);
  for (let t = 0; t < idx.length; t += 3) {
    const [a, b, c] = [3 * idx[t], 3 * idx[t + 1], 3 * idx[t + 2]];
    const ux = pos[b] - pos[a], uy = pos[b + 1] - pos[a + 1], uz = pos[b + 2] - pos[a + 2], vx = pos[c] - pos[a], vy = pos[c + 1] - pos[a + 1], vz = pos[c + 2] - pos[a + 2];
    const x = uy * vz - uz * vy, y = uz * vx - ux * vz, z = ux * vy - uy * vx;
    for (const k of [a, b, c]) { nor[k] += x; nor[k + 1] += y; nor[k + 2] += z; }
  }
  for (let k = 0; k < nor.length; k += 3) {
    const l = Math.hypot(nor[k], nor[k + 1], nor[k + 2]) || 1;
    nor[k] /= l; nor[k + 1] /= l; nor[k + 2] /= l;
  }
  return nor;
}

/** Puts the pieces of a layer into `pack`; the entry for the document. */
export const packed = (pack, layer, piece) => ({ layer, v: pack.add(piece.v), a: pack.add(piece.a), i: pack.add(piece.i), n: piece.vertices, k: piece.indices, f: piece.format, box: piece.box });
