// A tile GLB of the old builders (meshopt buffers, no textures) as typed arrays: one entry for each primitive, in game coordinates.
import { MeshoptDecoder } from 'meshoptimizer';

const GLB_MAGIC = 0x46546c67, CHUNK_JSON = 0x4e4f534a, CHUNK_BIN = 0x004e4942;
const COMPONENT = { 5120: Int8Array, 5121: Uint8Array, 5122: Int16Array, 5123: Uint16Array, 5125: Uint32Array, 5126: Float32Array };
const SCALE = { 5120: 1 / 127, 5121: 1 / 255, 5122: 1 / 32767, 5123: 1 / 65535 };
const SIZE = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4, MAT4: 16 };

/** The JSON and the binary chunk of a GLB. */
function parseGlb(buf) {
  const dv = new DataView(buf);
  if (dv.getUint32(0, true) !== GLB_MAGIC) throw new Error('not a GLB');
  let off = 12, json = null, bin = null;
  while (off < buf.byteLength) {
    const len = dv.getUint32(off, true), type = dv.getUint32(off + 4, true);
    const data = new Uint8Array(buf, off + 8, len);
    if (type === CHUNK_JSON) json = JSON.parse(new TextDecoder().decode(data));
    else if (type === CHUNK_BIN) bin = data;
    off += 8 + len;
  }
  return { json, bin };
}

/** The bytes of each bufferView (meshopt-compressed views decoded). */
async function bufferViews(json, bin) {
  await MeshoptDecoder.ready;
  const buffers = json.buffers.map((b) => (b.uri ? null : bin));      // a GLB has one binary chunk; fallback buffers are empty
  return (json.bufferViews ?? []).map((bv) => {
    const ext = bv.extensions?.EXT_meshopt_compression;
    if (ext) {
      const src = buffers[ext.buffer];
      const out = new Uint8Array(ext.count * ext.byteStride);
      MeshoptDecoder.decodeGltfBuffer(out, ext.count, ext.byteStride, new Uint8Array(src.buffer, src.byteOffset + (ext.byteOffset ?? 0), ext.byteLength), ext.mode, ext.filter);
      return { data: out, stride: ext.byteStride };
    }
    const src = buffers[bv.buffer];
    return { data: new Uint8Array(src.buffer, src.byteOffset + (bv.byteOffset ?? 0), bv.byteLength), stride: bv.byteStride ?? 0 };
  });
}

/** A typed array of an accessor (de-interleaved when the view has a stride). */
function accessor(json, views, index) {
  const a = json.accessors[index];
  const T = COMPONENT[a.componentType], n = SIZE[a.type];
  const out = new T(a.count * n);
  if (a.bufferView === undefined) return out;
  const v = views[a.bufferView];
  const elem = n * T.BYTES_PER_ELEMENT;
  const stride = v.stride || elem;
  const base = v.data.byteOffset + (a.byteOffset ?? 0);
  if (stride === elem && base % T.BYTES_PER_ELEMENT === 0) {
    out.set(new T(v.data.buffer, base, a.count * n));
    return out;
  }
  const dv = new DataView(v.data.buffer);
  const get = { 5120: 'getInt8', 5121: 'getUint8', 5122: 'getInt16', 5123: 'getUint16', 5125: 'getUint32', 5126: 'getFloat32' }[a.componentType];
  for (let i = 0; i < a.count; i++) for (let k = 0; k < n; k++) out[i * n + k] = dv[get](base + i * stride + k * T.BYTES_PER_ELEMENT, true);
  return out;
}

/** The world matrix (column-major 16) of a node. */
function nodeMatrix(node) {
  if (node.matrix) return Float64Array.from(node.matrix);
  const [tx, ty, tz] = node.translation ?? [0, 0, 0];
  const [qx, qy, qz, qw] = node.rotation ?? [0, 0, 0, 1];
  const [sx, sy, sz] = node.scale ?? [1, 1, 1];
  const xx = qx * qx, yy = qy * qy, zz = qz * qz, xy = qx * qy, xz = qx * qz, yz = qy * qz, wx = qw * qx, wy = qw * qy, wz = qw * qz;
  return Float64Array.of(
    (1 - 2 * (yy + zz)) * sx, 2 * (xy + wz) * sx, 2 * (xz - wy) * sx, 0,
    2 * (xy - wz) * sy, (1 - 2 * (xx + zz)) * sy, 2 * (yz + wx) * sy, 0,
    2 * (xz + wy) * sz, 2 * (yz - wx) * sz, (1 - 2 * (xx + yy)) * sz, 0,
    tx, ty, tz, 1);
}
const isIdentity = (m) => m[0] === 1 && m[5] === 1 && m[10] === 1 && m[12] === 0 && m[13] === 0 && m[14] === 0 && m[1] === 0 && m[2] === 0 && m[4] === 0 && m[6] === 0 && m[8] === 0 && m[9] === 0;

function transform(pos, nor, m) {
  for (let i = 0; i < pos.length; i += 3) {
    const x = pos[i], y = pos[i + 1], z = pos[i + 2];
    pos[i] = m[0] * x + m[4] * y + m[8] * z + m[12];
    pos[i + 1] = m[1] * x + m[5] * y + m[9] * z + m[13];
    pos[i + 2] = m[2] * x + m[6] * y + m[10] * z + m[14];
    if (nor) {
      const nx = nor[i], ny = nor[i + 1], nz = nor[i + 2];
      let ox = m[0] * nx + m[4] * ny + m[8] * nz, oy = m[1] * nx + m[5] * ny + m[9] * nz, oz = m[2] * nx + m[6] * ny + m[10] * nz;
      const l = Math.hypot(ox, oy, oz) || 1;
      nor[i] = ox / l; nor[i + 1] = oy / l; nor[i + 2] = oz / l;
    }
  }
}

/** The meshes of a tile GLB: one entry per primitive, with the node name and the material name. */
export async function readTile(buf) {
  const { json, bin } = parseGlb(buf);
  const views = await bufferViews(json, bin);
  const meshes = [];
  let extras = null, detail = null, water = null;
  const visit = (ni, parent, up) => {
    const node = json.nodes[ni], path = [...up, node.name ?? ''];
    let m = nodeMatrix(node);
    if (parent) m = mul(parent, m);
    if (node.name === 'town_extras') extras = JSON.parse(node.extras?.json ?? '{}');
    if (node.name === 'detail_extras') detail = JSON.parse(node.extras?.json ?? '{}');
    if (node.name === 'water_extras') water = JSON.parse(node.extras?.json ?? '{}');
    if (node.mesh !== undefined) {
      for (const prim of json.meshes[node.mesh].primitives) {
        const at = prim.attributes;
        const pos = accessor(json, views, at.POSITION);
        let nor = at.NORMAL !== undefined ? accessor(json, views, at.NORMAL) : null;
        if (nor && !(nor instanceof Float32Array)) nor = Float32Array.from(nor, (v) => v * SCALE[json.accessors[at.NORMAL].componentType]);
        if (!isIdentity(m)) transform(pos, nor, m);
        const f32 = (a) => (a === undefined ? null : Float32Array.from(accessor(json, views, a)));
        let idx = prim.indices !== undefined ? accessor(json, views, prim.indices) : null;
        if (!idx) { idx = new Uint32Array(pos.length / 3); for (let i = 0; i < idx.length; i++) idx[i] = i; }
        else if (!(idx instanceof Uint32Array)) idx = Uint32Array.from(idx);
        let col = null;
        if (at.COLOR_0 !== undefined) {
          const c = accessor(json, views, at.COLOR_0);
          const scale = SCALE[json.accessors[at.COLOR_0].componentType] ?? 1;
          col = scale === 1 ? c : Float32Array.from(c, (v) => v * scale);
        }
        meshes.push({
          name: node.name, path, material: json.materials?.[prim.material]?.name ?? '',
          pos, nor, uv: f32(at.TEXCOORD_0), uv1: f32(at.TEXCOORD_1), uv2: f32(at.TEXCOORD_2), col,
          fid: f32(at._FEATURE_ID_0), fid1: f32(at._FEATURE_ID_1), idx,
        });
      }
    }
    for (const c of node.children ?? []) visit(c, m, path);
  };
  for (const ni of json.scenes?.[json.scene ?? 0]?.nodes ?? []) visit(ni, null, []);
  return { meshes, extras: extras ?? {}, detail, water };
}

function mul(a, b) {
  const o = new Float64Array(16);
  for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) {
    o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3];
  }
  return o;
}

