// The houses of the site in the order of the server, each with its frame and its plan (houses.js of the old game). A house
// that is turned (house 20, the water tower) has its rules in its own frame: a point of house 20 there has the numbers of the
// same point of house 16.
import { plan14, plan16, plan18, plan22, planG, planKV, planWT, vertexCode } from './plans.js';

const OWNS = [/^(?:(?:solid|deco|glass)__[A-D]_|col$|door_(?![KJTNQV])|prop_(?!K20_))/, /^(?:(?:solid|deco|glass)__K[1-5]_|col__K18$|door_K[1-5]_)/,
  /^(?:(?:solid|deco|glass)__K[6-9]_|col__K20$|door_K20_|prop_K20_)/, /^(?:(?:solid|deco|glass)__J[1-3]_|col__K14$|door_J[1-3]_)/,
  /^(?:(?:solid|deco|glass)__T[12]_|door_T[12]_)/, /^(?:(?:solid|deco|glass)__N[1-5]_|door_N[1-5]_)/, /^(?:(?:solid|deco)__Q\d_|col__Q\d_|door_Q\d_)/,
  /^(?:(?:solid|deco)__V\d\d_|col__V$|door_V\d\d_)/];
/** The house of a top node of the model, -1 = the yard. */
export const houseOf = (name) => OWNS.findIndex((r) => r.test(name));

export function frame({ x, y, z, yaw }) {
  const cos = Math.cos(yaw), sin = Math.sin(yaw);
  return {
    x, y, z, yaw, cos, sin, turned: true,
    local: (gx, gz) => [(gx - x) * cos - (gz - z) * sin, (gx - x) * sin + (gz - z) * cos],
    world: (lx, lz) => [x + lx * cos + lz * sin, z - lx * sin + lz * cos],
  };
}
const SAME = { x: 0, y: 0, z: 0, yaw: 0, cos: 1, sin: 0, turned: false, local: (x, z) => [x, z], world: (x, z) => [x, z] };

/** @param {object} meta k16_meta.json @param {object} kv kvartal.json */
export function createHouses(meta, kv) {
  const p16 = plan16(meta), parts = kv.parts.map((p) => ({ ...p, frame: frame(p) }));
  return [['16', p16, SAME], ['18', plan18(meta.k18), SAME], ['20', p16, frame(meta.k20)], ['14', plan14(meta.k14), SAME], ['WT', planWT(meta.wt), frame(meta.wt)],
    ['22', plan22(meta.k22), SAME], ['G', planG(meta.gar), SAME], ['KV', planKV(parts), SAME]].map(([key, plan, site], id) => ({ id, key, plan, ...site }));
}

/**
 * How holes cut the vertices of a static node: { kind (vertexCode), floor (its triangles need `floorAt`) }. The yard of a
 * house (level `site`) and the ground are never cut.
 */
export function cutKind(house, name) {
  const { plan, key } = house;
  if (plan.codeOf) return { kind: plan.codeOf(name) < 0 ? 0 : name.startsWith('deco') ? 2 : 1, floor: true };
  const m = /^(solid|deco|glass)__([KJTNQ]\d|[A-D])_(\w+)$/.exec(name);
  if (!m || !plan.levels.includes(m[3])) return { kind: 0, floor: false };
  const block = m[2].length === 1 ? 'ABCD'.indexOf(m[2]) : key === '20' ? +m[2][1] - 6 : +m[2][1] - 1;
  if (block < 0 || block >= plan.nBlocks) return { kind: 0, floor: false };
  return { kind: m[1] === 'solid' ? 1 : 2, floor: !!plan.rows };
}

/** The code of the 3 vertices of a clockwise triangle in a house with turned rows: the floor of the box 2 cm behind the middle of its face. */
export function floorCode(house, kind, a, b, c) {
  const e = [b[0] - a[0], b[1] - a[1], b[2] - a[2]], f = [c[0] - a[0], c[1] - a[1], c[2] - a[2]];
  const n = [e[1] * f[2] - e[2] * f[1], e[2] * f[0] - e[0] * f[2], e[0] * f[1] - e[1] * f[0]], l = Math.hypot(...n) || 1;
  return vertexCode(kind, house.plan.floorAt((a[0] + b[0] + c[0]) / 3 + 0.02 * n[0] / l, (a[2] + b[2] + c[2]) / 3 + 0.02 * n[2] / l));
}
