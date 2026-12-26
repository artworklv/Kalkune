// A model of flattenGlb.js as typed arrays, with the place of each node.
import { flattenGlb } from './flattenGlb.js';

export async function readFlat(data) {
  const buf = await flattenGlb(data);
  const n = new DataView(buf).getUint32(12, true), base = 28 + n;
  const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 20, n)));
  const floats = (a, size) => new Float32Array(buf, base + doc.runs[a][0], doc.runs[a][1] * size);
  return {
    doc,
    primitive(p) {
      const at = p.attributes;
      return {
        pos: floats(at.POSITION, 3), nor: at.NORMAL === undefined ? null : floats(at.NORMAL, 3), uv: at.TEXCOORD_0 === undefined ? null : floats(at.TEXCOORD_0, 2),
        col: at.COLOR_0 === undefined ? null : floats(at.COLOR_0, 4), idx: new Uint32Array(buf, base + doc.runs[p.indices][0], doc.runs[p.indices][1]),
      };
    },
    image: (i) => new Uint8Array(buf, base + doc.images[i].run[0], doc.images[i].run[1]),
  };
}

export const IDENTITY = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
/** Column-major a × b. */
export function multiply(a, b) {
  const o = new Array(16);
  for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) o[4 * c + r] = a[r] * b[4 * c] + a[4 + r] * b[4 * c + 1] + a[8 + r] * b[4 * c + 2] + a[12 + r] * b[4 * c + 3];
  return o;
}
export function matrixOf(n) {
  if (n.matrix) return n.matrix;
  const [x, y, z, w] = n.rotation ?? [0, 0, 0, 1], [a, b, c] = n.scale ?? [1, 1, 1], [tx, ty, tz] = n.translation ?? [0, 0, 0];
  return [(1 - 2 * (y * y + z * z)) * a, 2 * (x * y + z * w) * a, 2 * (x * z - y * w) * a, 0,
    2 * (x * y - z * w) * b, (1 - 2 * (x * x + z * z)) * b, 2 * (y * z + x * w) * b, 0,
    2 * (x * z + y * w) * c, 2 * (y * z - x * w) * c, (1 - 2 * (x * x + y * y)) * c, 0, tx, ty, tz, 1];
}
export const place = (m, x, y, z) => [m[0] * x + m[4] * y + m[8] * z + m[12], m[1] * x + m[5] * y + m[9] * z + m[13], m[2] * x + m[6] * y + m[10] * z + m[14]];
export const turn = (m, x, y, z) => { const v = [m[0] * x + m[4] * y + m[8] * z, m[1] * x + m[5] * y + m[9] * z, m[2] * x + m[6] * y + m[10] * z], l = Math.hypot(...v) || 1; return v.map((c) => c / l); };
