// The lamps, switches, panels and meters of the houses, their numbers and the grid that tells which 2 lamps shine on a
// point (lights.js of the old game; docs/original-agents.md, sections 2a and 2e). `buildLamps` runs in the worker, `rules`
// writes the constants of the shader (tools/lamp_rules.mjs -> game/world/lamp_rules.gdshaderinc), the tests read all.
//
// Numbers: house 16, house 18, house 20 (the entries of house 16 in its frame), house 14, the garages, the quarter: the
// same for all clients and the server.
import { createPack } from './pack.js';

const LEVELS = ['B1', 'F1', 'F2', 'F3', 'F4', 'F5', 'AT'];      // houses 16 and 20
const LEVELS_K = { 18: ['B1', 'F1', 'F2', 'F3'], 14: ['B1', 'F1', 'F2', 'F3', 'F4', 'F5'] };      // houses 18 and 14: the levels with lamps
const FH = 2.8, CEIL = 2.58;                          // floor to floor, floor to ceiling (build_k16.py)
const GRID_W = 1288, GRID_H = 204, CELL = 0.05, GRID_MIN = -0.2;     // house 16: 64.4 x 10.2 m for each level
// Houses 18 and 14 (the `K` in a name):
const CELL_K = 0.1, PAD_K = 0.2;                      // house 18: 30 x 78 m for each level, 3.7 MB with these cells; house 14: 15 x 49 m, 1.8 MB
const EDGE_K = 0.16;                                  // the outer walls are the open air to this depth, as in house 16
const EPS_K = 0.0015;                                 // a wall face on the edge of a cell lights both cells
const GROW_K = 2;                                     // the light of a room goes this many cells into its walls (reveals, door leaves)
const FACE_K = 0.005;                                 // a surface reads the cell this far in front of it: a face on the edge of 2 cells has one answer
const GAR = 6, GAR_OUT = 0.07;                        // the garages: the index of the house; a surface reads the cell this far in front of it
const NO_LAMP = 65535;                                // a cell inside the walls of the house without a lamp
const ATTIC = 13.9;                                   // above this height no lamp shines
const BOUNCE = 0.35;                                  // part of the light that the room reflects
const BODY_IN = 0.3;
const BODY16 = [0.3, -2.4, 0.3, 63.7, 13.7, 9.5];
const OUTS_MORE = 8;                                  // places for the nearest lamps of the roads
// The meters of a panel are 4: the flats that they feed are `sides` of a plan.
const METERS = 4;

export const LAMP_KINDS = {
  chandelier: { color: 0xffb469, power: 6.0, range: 9, glow: 2.2, at: [0, -0.25, 0], hit: 0.30, half: 0 },
  abazhur: { color: 0xff9a4d, power: 3.4, range: 7, glow: 1.6, at: [0, -0.47, 0], hit: 0.24, half: 0 },
  plafond: { color: 0xffc98a, power: 3.2, range: 7, glow: 2.0, at: [0, -0.10, 0], hit: 0.15, half: 0 },
  bulb_ceiling: { color: 0xffb469, power: 2.6, range: 7, glow: 5, at: [0, -0.38, 0], hit: 0.07, half: 0, bulb: true },
  bulb_wall: { color: 0xffb469, power: 2.6, range: 7, glow: 5, at: [0, 0.075, 0.10], hit: 0.07, half: 0, bulb: true },
  fluor_wood: { color: 0xffc266, power: 5.0, range: 8, glow: 1.8, at: [0, -0.13, 0], hit: 0.13, half: 0.55, start: true },
  fluor_flat: { color: 0xf2f3d6, power: 5.5, range: 8, glow: 2.0, at: [0, -0.09, 0], hit: 0.13, half: 0.55, start: true },
  bulkhead: { color: 0xffc98a, power: 2.4, range: 8, glow: 2.5, at: [0, -0.06, 0], hit: 0.11, half: 0 },
  bell: { color: 0xffd6a0, power: 24, range: 16, glow: 5, at: [0, -0.38, 0], hit: 0.10, half: 0, bulb: true, model: 'bulb_ceiling' },      // under the steel shade of a hall of the boiler house
  street: { color: 0xffb057, power: 30, range: 26, glow: 4, at: [0, 7.15, 1.45], hit: 0.30, half: 0, warm: 8, real: false },
};

// Integer hash of 3 numbers -> [0, 1): the same on all clients.
export function hash(a, b = 0, c = 0) {
  let h = Math.imul(a | 0, 0x9e3779b1) ^ Math.imul((b | 0) + 0x7f4a7c15, 0x85ebca6b) ^ Math.imul((c | 0) + 0x165667b1, 0xc2b2ae35);
  h ^= h >>> 16; h = Math.imul(h, 0x7feb352d);
  h ^= h >>> 15; h = Math.imul(h, 0x846ca68b);
  h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
}

const ROOM_TYPES = { 'комната': 'room', 'комната отдыха': 'room', 'кухня': 'kitchen', 'прихожая': 'hall', 'коридор': 'hall', 'холл': 'hall' };
const roomType = (name) => ROOM_TYPES[name.toLowerCase()] ?? ROOM_TYPES[name.toLowerCase().replace(/ \d[\d/]*$/, '')] ?? 'bath';

// Houses 16 and 20: level row of the grid for a point of the frame of the house, as `k16LCell` (GLSL) below.
function gridRow(x, y, z) {
  const xw = ((x % 16) + 16) % 16;
  if (xw > 6.4 && xw < 9.6 && z < 4.9) return Math.min(6, Math.max(0, Math.floor((y + 0.6) / FH) + 1));     // stair hall: between 2 bulbs
  return y < -0.11 ? 0 : Math.min(6, Math.floor((y + 0.11) / FH) + 1);
}

/** The whole plan from k16_meta.json and kvartal.json. */
export function lampPlan(siteMeta, kv) {
  const h = siteMeta.houses.length, L = siteMeta.lamps.length, S = siteMeta.switches.length;
  const meta = { ...siteMeta, kv, houses: [...siteMeta.houses, kv.houses], lamps: [...siteMeta.lamps, ...kv.lamps.map((m) => ({ ...m, h, sw: m.sw < 0 ? -1 : m.sw + S }))],
    switches: [...siteMeta.switches, ...kv.switches.map((m) => ({ ...m, h, lamps: m.lamps.map((i) => i + L) }))] };
  const k20 = { ...meta.k20, cos: Math.cos(meta.k20.yaw), sin: Math.sin(meta.k20.yaw) };
  const PLAN16 = {
    levels: LEVELS,
    /** The level row of a height in a room. */
    row: (y) => (y < -0.11 ? 0 : Math.min(6, Math.floor((y + 0.11) / FH) + 1)),
    stair(x, z) {
      const xw = ((x % 16) + 16) % 16;
      return xw > 6.4 && xw < 9.6 && z > 0 && z < 4.9;
    },
    /** The camera is inside the house. */
    inside: (x, y, z) => x > 0 && x < 64 && z > 0 && z < 9.8 && y < 15.2,
    floor: (li) => (li === 0 ? -2.4 : (li - 1) * FH),
    top: (li) => (li === 0 ? 0.4 : li * FH),
    section: (m) => Math.floor(m.p[0] / 16),
    panelLevel: (m) => Math.min(5, Math.floor(m.p[1] / FH) + 1),
    flat: (sec, li, side) => `${'ABCD'[sec]}-${LEVELS[li]}-${side}`,
    // From the landing the east flat (3 rooms) is on the left, the west flat (2 rooms) on the right.
    sides: ['R', 'L', 'M', null],
  };
  /**
   * The plan of house 18 or of house 14 from its data of the meta: `key` = '18' or '14' (`meta.k18`, `meta.k14`),
   * `h` = the index of the house. `grid` of the plan = the grid of the house (`shaders` tells its fields; also `K`,
   * `halls`, `open`, `inHall`, `gridRow` and `y0`, the floor of its basement). A house of this kind has its own plan.
   */
  function kPlan(key, h) {
    const K = meta[`k${key}`], levels = LEVELS_K[key], last = levels.length - 1;
    const floors = levels.map((l) => K.floors[l]), ceils = levels.map((l) => K.ceil[l]);
    const slabs = floors.slice(1).map((f, i) => (ceils[i] + f) / 2);      // the middle of each floor slab
    // The stair halls (2 cm into their walls), from the entries of the landing bulbs. A bulb with `column` is in the
    // hall when its room is the hall. House 14: 3 cm into the side walls, a window sash of tower S1 is at 2 cm.
    const side = key === '14' ? 0.03 : 0.02;
    const bulbs = meta.lamps.filter((m) => m.h === h && m.stair), halls = [];
    for (const m of bulbs) {
      if (m.column < 1 || halls.some((s) => s.sec === m.sec)) continue;
      const [x0, x1, z0, z1] = m.rooms[0];
      halls.push({ sec: m.sec, hall: m.rooms[0], rule: [x0 - 0.02, x1 + 0.02, z0 - side, z1 + side] });
    }
    const inHall = (m) => halls.some((s) => s.sec === m.sec && s.hall.every((v, i) => v === m.rooms[0][i]));
    // The heights between the level rows of a stair hall: the heights of its bulbs. House 18: the hall goes down to
    // the basement and has a bulb there (`open`). House 14: the hall starts at the street door, on a slab of 0.2 m
    // above a room of the basement; the bulb of column 0 is in the room at the foot of the flight behind the landing.
    const cuts = slabs.map(() => 1e3);
    for (const m of bulbs) if (m.column < last && inHall(m)) cuts[m.column] = m.p[1];
    const open = bulbs.some((m) => m.column === 0 && inHall(m));
    if (!open) cuts[0] = K.entry - 0.1;
    const inStair = (x, z) => {
      for (const { rule: r } of halls) if (x > r[0] && x < r[1] && z > r[2] && z < r[3]) return true;
      return false;
    };
    const count = (list, y) => {
      let n = 0;
      for (const v of list) n += y >= v;
      return n;
    };
    const row = (y) => count(slabs, y);
    // The loggias of house 14 are cut into its box (those of house 18 stand in front of its boxes): the body for the
    // yard lamps ends at the wall behind them.
    const bodyEnd = (b) => Math.min(b[2], ...K.loggias.filter((r) => r[0] > b[0] && r[2] <= b[2] && r[1] > b[1] && r[3] < b[3]).map((r) => r[0]));
    const x0 = Math.min(...K.boxes.map((b) => b[0])) - PAD_K, z0 = Math.min(...K.boxes.map((b) => b[1])) - PAD_K;
    return {
      levels,
      row,
      stair: inStair,
      inside: (x, y, z) => y < K.roof + 1.5 && K.boxes.some((b) => x > b[0] && x < b[2] && z > b[1] && z < b[3]),
      floor: (li) => floors[li],
      top: (li) => (li < last ? floors[li + 1] : K.floors.AT ?? K.roof),      // house 18 has no attic
      section: (m) => m.sec,
      panelLevel: (m) => levels.indexOf(m.lvl),
      flat: (sec, li, side) => `${sec}-${levels[li]}-${side}`,
      // From the landing flat L is on the left, flat R on the right, flat M (house 14, floors 2..5) straight ahead
      // (AGENTS.md, section 3).
      sides: ['L', 'R', 'M', null],
      grid: {
        id: h, key, K, halls, open, inHall, slabs, cuts, y0: floors[0], top: ceils[last] + 0.1,      // the attic of house 14 has no lamp
        x0, z0, u0: 0,
        nx: Math.ceil((Math.max(...K.boxes.map((b) => b[2])) + PAD_K - x0) / CELL_K),
        nz: Math.ceil((Math.max(...K.boxes.map((b) => b[3])) + PAD_K - z0) / CELL_K),
        gridRow: (x, y, z) => (inStair(x, z) ? count(cuts, y) : row(y)),
        rules: halls.length ? halls.map((s) => s.rule) : [[0, 0, 0, 0]],
        // the tower of a stair hall of house 18 (1.2 m) is too thin for a part of the body
        body: K.boxes.filter((b) => Math.min(b[2] - b[0], b[3] - b[1]) > 2).map((b) => [b[0] + BODY_IN, b[1] + BODY_IN, bodyEnd(b) - BODY_IN, b[3] - BODY_IN]),
        bodyY: [floors[0], K.roof - BODY_IN],
      },
    };
  }
  // The garages: one level, no stair hall. `gar` = their grid (see the head of this file).
  function garPlan() {
    const Q = (meta.gar?.gates ?? []).flatMap((g) => g.q);
    const x0 = Math.min(...Q.map((q) => q[0])) - PAD_K, z0 = Math.min(...Q.map((q) => q[1])) - PAD_K;
    return {
      levels: ['G'], row: () => 0, stair: () => false, inside: () => false, floor: () => 0, top: () => 0,
      section: (m) => m.sec, panelLevel: () => 0, flat: () => null, sides: [], whole: true,
      gar: Q.length ? {
        x0, z0, u0: 0,
        nx: Math.ceil((Math.max(...Q.map((q) => q[0])) + PAD_K - x0) / CELL_K), nz: Math.ceil((Math.max(...Q.map((q) => q[1])) + PAD_K - z0) / CELL_K),
      } : null,
    };
  }
  // the water tower and house 22 have no lamps: their places in `houses` are empty
  const BARE = { ...garPlan(), gar: null };
  /**
   * The quarter at Jubilejas iela (`zones` of kvartal.json): each zone has a grid in the axes of its building, with one
   * layer for each storey (`cuts`); `ox`, `oz` = its corner (game point), `c`, `s` = its x axis.
   */
  function kvPlan() {
    const list = meta.kv.zones.map((z) => {
      const P = meta.kv.parts[z.part], c = Math.cos(P.yaw), s = -Math.sin(P.yaw), [x0, y0, x1, y1] = z.box;
      return {
        z, part: z.part, x0, y0, ox: P.x + x0 * c - y0 * s, oz: P.z + x0 * s + y0 * c, c, s, w: x1 - x0, l: y1 - y0, cell: z.cell, out: 0.7 * z.cell,
        cuts: [0, 1].map((i) => (i < z.cuts.length ? P.y + z.cuts[i] : 1e3)), top: P.y + z.top, y: P.y, nx: Math.ceil((x1 - x0) / z.cell), ny: Math.ceil((y1 - y0) / z.cell), u0: 0, v0: 0,
      };
    });
    const zs = meta.kv.parts.map((p) => p.z);
    const zoneAt = (x, z, pad = 0) => list.find((Z) => {
      const dx = x - Z.ox, dz = z - Z.oz, qx = dx * Z.c + dz * Z.s, qy = dz * Z.c - dx * Z.s;
      return qx > -pad && qy > -pad && qx < Z.w + pad && qy < Z.l + pad;
    });
    const rowOf = (Z, y) => (y > Z.cuts[0] ? 1 : 0) + (y > Z.cuts[1] ? 1 : 0);
    return {
      levels: ['L0', 'L1', 'L2', 'B1'], whole: true, zones: { list, min: Math.min(...zs) - 80, max: Math.max(...zs) + 80, rowOf },
      row: (y, x, z) => { const Z = zoneAt(x, z, 1); return Z ? rowOf(Z, y) : 0; },
      stair: () => false, inside: () => false, floor: () => 0, top: () => 0, section: () => 0, panelLevel: () => 0, flat: () => null, sides: [],
    };
  }
  // houses[h]: 0 house 16, 1 house 18, 2 house 20, 3 house 14, 6 the garages, the last one the quarter
  const houses = [[PLAN16, null], [kPlan('18', 1), null], [PLAN16, k20], [kPlan('14', 3), null], ...meta.houses.slice(4).map((h) => [h.key === 'KV' ? kvPlan() : h.key === 'G' ? garPlan() : BARE, null])].map(([plan, f], id) => (
    { id, plan, x: f?.x ?? 0, y: f?.y ?? 0, z: f?.z ?? 0, yaw: f?.yaw ?? 0, cos: f?.cos ?? 1, sin: f?.sin ?? 0, lamps: [], switches: [], panels: [], meters: [], meterOf: new Map() }));
  // a game point in the frame of a house, and back
  const localX = (H, x, z) => (x - H.x) * H.cos - (z - H.z) * H.sin;
  const localZ = (H, x, z) => (x - H.x) * H.sin + (z - H.z) * H.cos;
  const point = (H, p) => [H.x + p[0] * H.cos + p[2] * H.sin, H.y + p[1], H.z - p[0] * H.sin + p[2] * H.cos];

  // The entries of the meta in the order of their numbers
  const ofHouse = (list, h) => list.filter((m) => (h === 2 ? !m.h : (m.h ?? 0) === h));
  const numbered = (list) => {
    if (list.some((m, j) => j > 0 && (m.h ?? 0) < (list[j - 1].h ?? 0))) throw new Error('k16_meta.json: the lamps, switches and panels must be in the order of the houses 16, 18, 14, ...');
    return houses.flatMap((H) => ofHouse(list, H.id).map((m) => [m, H.id]));
  };
  // An index of the meta in an entry of house h -> the number in the game: + shift[h]. The entries of house 20 stand
  // between those of house 18 and those of house 14 (and of the garages).
  const shifts = (list) => {
    const n16 = ofHouse(list, 0).length;
    return houses.map((H) => (H.id < 2 ? 0 : H.id === 2 ? n16 + ofHouse(list, 1).length : n16));
  };
  const lampShifts = shifts(meta.lamps), switchShifts = shifts(meta.switches);
  const lampShift = (h) => lampShifts[h], switchShift = (h) => switchShifts[h];

  const lamps = numbered(meta.lamps).map(([m, h], i) => {
    const H = houses[h], def = LAMP_KINDS[m.k], c = Math.cos(m.r), s = Math.sin(m.r), [ox, oy, oz] = def.at;
    const [x0, x1, z0, z1] = m.rooms[0] ?? [0, 0, 0, 0], [w, l] = m.size ?? [x1 - x0, z1 - z0];
    const stair = !!m.stair, column = m.column ?? -1, li = H.plan.levels.indexOf(m.lvl);
    // 12% of the landing bulbs are dead: by the meta in houses 16, 18 and 14, by a hash in house 20
    const dead = h === 2 && stair && column >= 1 ? hash(i, 12) < 0.12 : !!m.dead, pos = point(H, [m.p[0] + ox * c + oz * s, m.p[1] + oy, m.p[2] - ox * s + oz * c]);
    const lamp = { i, h, k: m.k, at: point(H, m.p), pos: { x: pos[0], y: pos[1], z: pos[2] }, yaw: m.r + H.yaw, li, lvl: m.lvl, rooms: m.rooms, sw: m.sw < 0 ? -1 : m.sw + switchShift(h),
      stair, column, out: !!m.out, dead, apt: m.apt, name: m.name, sec: H.plan.section(m), sky: m.sky ?? 1, bounce: m.out ? 0 : BOUNCE * 4 * Math.PI / (2 * (w * l + CEIL * w + CEIL * l)),
      blinker: !!def.start && hash(i, 7) < 0.06, meter: -1 };
    H.lamps.push(lamp);
    return lamp;
  });
  const switches = numbered(meta.switches).map(([m, h], i) => {
    const sw = { i, h, at: point(houses[h], m.p), yaw: m.r + houses[h].yaw, lamps: m.lamps.map((j) => j + lampShift(h)) };
    houses[h].switches.push(sw);
    return sw;
  });
  const meters = [];
  const panels = numbered(meta.panels).map(([m, h], i) => {
    const H = houses[h], li = H.plan.panelLevel(m), sec = H.plan.section(m);
    H.panels.push(i);
    for (let n = 0; n < METERS; n++) {
      const side = H.plan.sides[n], meter = { i: i * METERS + n, h, li, sec, apt: side ? H.plan.flat(sec, li, side) : null };
      H.meters.push(meter);
      meters.push(meter);
      if (meter.apt) H.meterOf.set(meter.apt, meter);
    }
    return { i, h, li, at: point(H, m.p), yaw: m.r + H.yaw };
  });
  // the meter of each lamp: a lamp of a flat, or the landing bulb of a floor; the others have none
  for (const l of lamps) {
    const H = houses[l.h];
    l.meter = (l.apt ? H.meterOf.get(l.apt) : l.stair && l.column >= 1 ? H.meters.find((m) => !m.apt && m.li === l.column && m.sec === l.sec) : null)?.i ?? -1;
  }


  // A unit of the schedule: one switch with its lamps, or a lamp without a switch. units[j] = switch j.
  // `apt` = a number of the flat for the hash. House 20 has the flat IDs of house 16: the house is a part of the key,
  // so that the 2 houses have different evenings (house 16 comes first and keeps its numbers).
  const aptIds = new Map();
  const units = switches.map((s, j) => {
    const first = lamps[s.lamps[0]], key = first.apt && `${s.h}:${first.apt}`;
    if (key && !aptIds.has(key)) aptIds.set(key, aptIds.size);
    // no flat: the corridor of house 14 has the hours of the stair halls, a basement and a garage only their switch
    return { id: j, sw: j, h: s.h, lamps: s.lamps, type: first.apt ? 'flat' : first.lvl === 'B1' || first.lvl === 'G' ? 'none' : 'common', room: roomType(first.name), apt: key ? aptIds.get(key) : -1 };
  });
  for (const l of lamps) {
    if (l.sw >= 0) continue;
    units.push({ id: 1000 + l.i, sw: -1, h: l.h, lamps: [l.i], type: l.out || (l.stair && l.column >= 1) ? 'common' : 'none', room: '', apt: -1 });
  }


  // ---------------------------------------------------------------- textures: which lamps shine where
  // One texture: the grid of house 16 (GRID_W x GRID_H x 7 levels) and, to the right of it, the grids of house 18
  // and of house 14 (the z of the house along the width, its x and its levels along the height).
  const grids = houses.filter((H) => H.plan.grid).map((H) => H.plan.grid);
  let ATLAS_W = GRID_W;
  for (const G of grids) {
    G.u0 = ATLAS_W;
    ATLAS_W += G.nz;
  }
  const gar = houses[GAR].plan.gar;
  if (gar) {
    gar.u0 = ATLAS_W;
    ATLAS_W += gar.nz;
  }
  // the grids of the quarter in columns beside them
  const KV = houses.find((H) => H.plan.zones), zones = KV?.plan.zones;
  const COLUMN = 1428;
  let colW = 0, colH = COLUMN;
  for (const Z of [...(zones?.list ?? [])].sort((a, b) => b.ny - a.ny)) {
    const h = Z.nx * (Z.z.cuts.length + 1);
    if (colH + h > COLUMN) {
      ATLAS_W += colW;
      colW = Z.ny;
      colH = 0;
    }
    Z.u0 = ATLAS_W;
    Z.v0 = colH;
    colH += h;
  }
  ATLAS_W += colW;
  const ATLAS_H = Math.max(GRID_H * LEVELS.length, gar?.nx ?? 0, ...(zones?.list ?? []).map((Z) => Z.v0 + Z.nx * (Z.z.cuts.length + 1)), ...grids.map((G) => G.nx * (G.slabs.length + 1)));
  const grid = new Uint8Array(ATLAS_W * ATLAS_H * 4);
  const at16 = (i, k, row) => 4 * (i + ATLAS_W * (k + row * GRID_H));
  const atK = (G, ix, kz, row) => 4 * (G.u0 + kz + ATLAS_W * (ix + row * G.nx));
  const setCell = (o, slot, id) => {
    grid[o + slot * 2] = id & 255;
    grid[o + slot * 2 + 1] = id >> 8;
  };
  const idAt = (o, slot) => grid[o + slot * 2] + grid[o + slot * 2 + 1] * 256;
  // a lamp shines on a cell: the first lamp in slot 0, another lamp in slot 1
  const shine = (o, id) => {
    const a = idAt(o, 0);
    if (!a || a === NO_LAMP) setCell(o, 0, id);
    else if (a !== id) setCell(o, 1, id);
  };
  // House 16 (the lamps of house 20 are the same cells + `off20`): the cells with their centre in a room.
  const cells = (lo, hi, n) => [Math.max(0, Math.ceil((lo - GRID_MIN) / CELL - 0.5)), Math.min(n - 1, Math.floor((hi - GRID_MIN) / CELL - 0.5))];
  for (const l of houses[0].lamps) {
    if (l.stair || l.out) continue;
    for (const [x0, x1, z0, z1] of l.rooms) {
      const [i0, i1] = cells(x0, x1, GRID_W), [k0, k1] = cells(z0, z1, GRID_H);
      for (let k = k0; k <= k1; k++) for (let i = i0; i <= i1; i++) shine(at16(i, k, l.li), l.i + 1);
    }
  }
  // the stair halls are open from the basement to the 5th floor: a point gets the bulb below it and the bulb above it
  for (let sec = 0; sec < 4; sec++) {
    const bulbs = houses[0].lamps.filter((l) => l.stair && l.sec === sec);
    const [i0, i1] = cells(16 * sec + 6.4, 16 * sec + 9.6, GRID_W), [k0, k1] = cells(0, 4.9, GRID_H);
    for (let row = 0; row < LEVELS.length; row++) {
      const below = bulbs.find((l) => l.column === row - 1), above = bulbs.find((l) => l.column === row);
      for (let k = k0; k <= k1; k++) {
        for (let i = i0; i <= i1; i++) {
          const o = at16(i, k, row);
          grid[o] = grid[o + 1] = grid[o + 2] = grid[o + 3] = 0;
          if (below) setCell(o, 0, below.i + 1);
          if (above) setCell(o, 1, above.i + 1);
        }
      }
    }
  }
  // Houses 18 and 14. The cells are as wide as the thin walls, so a cell gets the lamp of each room that it touches
  // (a wall face is then lit by the lamp on its side: the lamp behind a face gives it no light). The walls have no
  // cell of a room: the light of the nearest room goes GROW_K cells into them, for the reveals and the door leaves.
  for (const H of houses) {
    const G = H.plan.grid;
    if (!G) continue;
    const { x0: gx, z0: gz, nx, nz, K } = G, rows = H.plan.levels.length;
    const at = (i, k, row) => atK(G, i, k, row);
    const inHall = (l) => l.stair && G.inHall(l);
    const inBox = (x, z) => K.boxes.some((b) => x >= b[0] && x <= b[2] && z >= b[1] && z <= b[3]);
    // EDGE_K and more behind the faces of the recess of a tower (it is open to -x and lies on the +z side of the
    // refuse chamber)
    const inWalls = (x, z) => inBox(x - EDGE_K, z) && inBox(x, z + EDGE_K);
    // the cells that touch [lo, hi] (`pad` wider), or the cells with their centre in it (pad < 0: narrower)
    const touch = (lo, hi, o, n, pad) => (pad < 0
      ? [Math.max(0, Math.ceil((lo - pad - o) / CELL_K - 0.5)), Math.min(n - 1, Math.floor((hi + pad - o) / CELL_K - 0.5))]
      : [Math.max(0, Math.floor((lo - pad - o) / CELL_K)), Math.min(n - 1, Math.floor((hi + pad - o) / CELL_K))]);
    for (const [bx0, bz0, bx1, bz1] of K.boxes) {      // inside the outer walls
      const [i0, i1] = touch(bx0, bx1, gx, nx, -EDGE_K), [k0, k1] = touch(bz0, bz1, gz, nz, -EDGE_K);
      for (let row = 0; row < rows; row++) for (let i = i0; i <= i1; i++) for (let k = k0; k <= k1; k++) setCell(at(i, k, row), 0, NO_LAMP);
    }
    // The loggias and the yard niches of house 14 are cut into its box: they and the faces of their walls are the open
    // air, as the facades. Else the light of a room goes through the wall and shows on the brick of the loggia.
    const openAir = ([ax0, az0, ax1, az1], row0, row1) => {
      const [i0, i1] = touch(ax0 - EDGE_K, ax1 + EDGE_K, gx, nx, -1e-6), [k0, k1] = touch(az0 - EDGE_K, az1 + EDGE_K, gz, nz, -1e-6);
      for (let row = row0; row <= row1; row++) for (let i = i0; i <= i1; i++) for (let k = k0; k <= k1; k++) setCell(at(i, k, row), 0, 0);
    };
    for (const r of K.loggias) openAir(r, 1, rows - 1);
    for (const r of K.niches ?? []) openAir(r, 0, 1);      // its floor is below the 1st floor
    const free = new Uint8Array(nx * nz * rows);          // the cells that touch a room: not a wall
    H.plan.levels.forEach((lvl, row) => {
      for (const r of K.levels[lvl].rooms) {
        const [i0, i1] = touch(r.X0, r.X1, gx, nx, EPS_K), [k0, k1] = touch(r.Y0, r.Y1, gz, nz, EPS_K);
        for (let i = i0; i <= i1; i++) for (let k = k0; k <= k1; k++) free[i + nx * (k + nz * row)] = 1;
      }
    });
    for (const l of H.lamps) {
      if (inHall(l) || l.out) continue;
      for (const [x0, x1, z0, z1] of l.rooms) {
        const [i0, i1] = touch(x0, x1, gx, nx, EPS_K), [k0, k1] = touch(z0, z1, gz, nz, EPS_K);
        for (let i = i0; i <= i1; i++) for (let k = k0; k <= k1; k++) shine(at(i, k, l.li), l.i + 1);
      }
    }
    // The stair halls are open from their lowest level (house 18: the basement, house 14: the street door) to the
    // roof: the bulb below a point and the bulb above it.
    const hall = new Uint8Array(nx * nz * rows);          // the cells with the light of a stair hall
    for (const { sec, hall: [x0, x1, z0, z1] } of G.halls) {
      const bulbs = H.lamps.filter((l) => l.sec === sec && inHall(l));
      const [i0, i1] = touch(x0, x1, gx, nx, EPS_K), [k0, k1] = touch(z0, z1, gz, nz, EPS_K);
      for (let row = G.open ? 0 : 1; row < rows; row++) {
        const below = bulbs.find((l) => l.column === row - 1), above = bulbs.find((l) => l.column === row);
        for (let i = i0; i <= i1; i++) {
          for (let k = k0; k <= k1; k++) {
            // house 14: the recess of the street door is in the rectangle of the hall, but in the open air
            if (!G.open && !inWalls(gx + (i + 0.5) * CELL_K, gz + (k + 0.5) * CELL_K)) continue;
            const o = at(i, k, row);
            grid[o] = grid[o + 1] = grid[o + 2] = grid[o + 3] = 0;
            if (below) setCell(o, 0, below.i + 1);
            if (above) setCell(o, 1, above.i + 1);
            hall[i + nx * (k + nz * row)] = 1;
          }
        }
      }
    }
    // The light of a stair hall goes only 1 cell into a wall: the wall with the street doors is 0.25 m thick, and its
    // outer face must stay in the open air (the bulbs behind it would give it their reflected light).
    const source = (i, k, row, pass) => {
      if (i < 0 || i >= nx || k < 0 || k >= nz || (pass && hall[i + nx * (k + nz * row)])) return false;
      const o = at(i, k, row), a = idAt(o, 0);
      return (a && a !== NO_LAMP) || idAt(o, 1) > 0;
    };
    for (let pass = 0; pass < GROW_K; pass++) {
      const fill = [];
      for (let row = 0; row < rows; row++) {
        for (let i = 0; i < nx; i++) {
          for (let k = 0; k < nz; k++) {
            if (free[i + nx * (k + nz * row)] || idAt(at(i, k, row), 0) !== NO_LAMP) continue;      // only a wall cell inside the house
            const di = source(i - 1, k, row, pass) ? -1 : source(i + 1, k, row, pass) ? 1 : 0;
            const dk = di ? 0 : source(i, k - 1, row, pass) ? -1 : source(i, k + 1, row, pass) ? 1 : 0;
            if (di || dk) fill.push(i, k, row, i + di, k + dk);
          }
        }
      }
      for (let j = 0; j < fill.length; j += 5) {
        const row = fill[j + 2], from = at(fill[j + 3], fill[j + 4], row);
        grid.copyWithin(at(fill[j], fill[j + 1], row), from, from + 4);
        hall[fill[j] + nx * (fill[j + 1] + nz * row)] = hall[fill[j + 3] + nx * (fill[j + 4] + nz * row)];
      }
    }
  }
  // The garages: the cells with their centre in a box (`q` = its corners: front left, front right, back right, back
  // left; `y` = floor, ceiling at the front, ceiling at the back).
  const garO = (i, k) => 4 * (gar.u0 + k + ATLAS_W * i);
  for (const { q, y, lamp } of gar ? meta.gar.gates : []) {
    const [a, b, , d] = q, ux = b[0] - a[0], uz = b[1] - a[1], wx = d[0] - a[0], wz = d[1] - a[1], uu = ux * ux + uz * uz, ww = wx * wx + wz * wz;
    const lo = (n, o) => Math.floor((Math.min(...q.map((p) => p[n])) - o) / CELL_K), hi = (n, o) => Math.ceil((Math.max(...q.map((p) => p[n])) - o) / CELL_K);
    for (let i = lo(0, gar.x0); i <= hi(0, gar.x0); i++) {
      for (let k = lo(1, gar.z0); k <= hi(1, gar.z0); k++) {
        const px = gar.x0 + (i + 0.5) * CELL_K - a[0], pz = gar.z0 + (k + 0.5) * CELL_K - a[1];
        const u = (px * ux + pz * uz) / uu, w = (px * wx + pz * wz) / ww;
        if (u < 0 || u > 1 || w < 0 || w > 1) continue;
        setCell(garO(i, k), 0, lamp + 1);
        setCell(garO(i, k), 1, Math.round((y[1] + (y[2] - y[1]) * w + 10) * 1000));
      }
    }
  }
  // The quarter: a cell gets the 2 nearest lamps of its room (the smallest room at the middle of the storey), a cell in a
  // wall those of the nearest room cell (2 cells: reveals, door leaves). Between the storeys the distance counts 3 times.
  const zoneO = (Z, i, k, row) => 4 * (Z.u0 + k + ATLAS_W * (Z.v0 + i + row * Z.nx));
  for (const Z of zones?.list ?? []) {
    const first = lampShift(KV.id) + meta.lamps.findIndex((m) => m.h === KV.id), cuts = Z.z.cuts;
    const own = new Map();      // lamp -> its place in the axes of the building
    const cut = !!meta.kv.parts[Z.part].cut;
    for (const R of Z.z.rooms) for (const id of R.l) {
      if (cut) (lamps[first + id].kv ??= []).push({ Z, r: R.r, lo: Z.y + R.z[0], hi: Z.y + R.z[1] });      // the room that a hole reaches (inRoom)
      const p = lamps[first + id].pos, dx = p.x - Z.ox, dz = p.z - Z.oz;
      own.set(id, [dx * Z.c + dz * Z.s + Z.x0, dz * Z.c - dx * Z.s + Z.y0, p.y - Z.y]);
    }
    const lows = [Math.min(...Z.z.rooms.map((r) => r.z[0])), ...cuts], highs = [...cuts, Z.z.top];
    const bySize = [...Z.z.rooms].sort((a, b) => (a.r[2] - a.r[0]) * (a.r[3] - a.r[1]) - (b.r[2] - b.r[0]) * (b.r[3] - b.r[1]));
    for (let row = 0; row <= cuts.length; row++) {
      const mid = (lows[row] + highs[row]) / 2, here = bySize.filter((r) => Math.min(r.z[1], highs[row]) - Math.max(r.z[0], lows[row]) > 0.4), filled = [];
      for (let i = 0; i < Z.nx; i++) {
        for (let k = 0; k < Z.ny; k++) {
          const x = Z.x0 + (i + 0.5) * Z.cell, y = Z.y0 + (k + 0.5) * Z.cell;
          const R = here.find((r) => x > r.r[0] && x < r.r[2] && y > r.r[1] && y < r.r[3]);
          if (!R) continue;
          let a = -1, b = -1, da = Infinity, db = Infinity;
          for (const id of R.l) {
            const [lx, ly, lz] = own.get(id), d = Math.hypot(lx - x, ly - y, 3 * (lz - mid));
            if (d < da) { b = a; db = da; a = id; da = d; } else if (d < db) { b = id; db = d; }
          }
          const o = zoneO(Z, i, k, row);
          setCell(o, 0, first + a + 1);
          if (b >= 0) setCell(o, 1, first + b + 1);
          filled.push(i, k);
        }
      }
      for (let step = Z.cell > 0.15 ? 1 : 2, list = filled; step > 0; step--) {
        const next = [];
        for (let j = 0; j < list.length; j += 2) {
          const from = zoneO(Z, list[j], list[j + 1], row);
          for (const [di, dk] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
            const i = list[j] + di, k = list[j + 1] + dk;
            if (i < 0 || k < 0 || i >= Z.nx || k >= Z.ny) continue;
            const o = zoneO(Z, i, k, row);
            if (idAt(o, 0)) continue;
            grid.copyWithin(o, from, from + 4);
            next.push(i, k);
          }
        }
        list = next;
      }
    }
  }
  const off20 = lampShift(2);

  // The 2 lamps (index + 1, 0 = none) that shine on a game point, and `yard` (the point is in the open air: not
  // inside the walls of a house). The twin of `k16LCell` (GLSL). The object is reused.
  const _cell = { a: 0, b: 0, yard: true };
  const inGrid16 = (x, z) => {
    const i = Math.floor((x - GRID_MIN) / CELL), k = Math.floor((z - GRID_MIN) / CELL);
    return i >= 0 && i < GRID_W && k >= 0 && k < GRID_H;
  };
  function cellAt(x, y, z) {
    const c = _cell;
    c.a = c.b = 0;
    if (zones && z < zones.max && z > zones.min) {
      for (const Z of zones.list) {
        const dx = x - Z.ox, dz = z - Z.oz, qx = dx * Z.c + dz * Z.s, qy = dz * Z.c - dx * Z.s;
        if (qx < 0 || qy < 0 || qx >= Z.w || qy >= Z.l || y > Z.top) continue;
        const o = zoneO(Z, Math.floor(qx / Z.cell), Math.floor(qy / Z.cell), zones.rowOf(Z, y));
        c.a = idAt(o, 0);
        c.b = idAt(o, 1);
        c.yard = false;
        if (c.a + c.b) return c;
      }
    }
    let qx = x, qy = y, qz = z, shift = 0, own = inGrid16(x, z);      // the point in the frame of the house
    if (!own) {
      qx = localX(houses[2], x, z);
      qy = y - houses[2].y;
      qz = localZ(houses[2], x, z);
      own = inGrid16(qx, qz);
      shift = off20;
    }
    if (own) {
      c.yard = qz < 0.16 || qz > 9.64 || qx < 0.16 || qx > 63.84;
      if (qy < ATTIC) {
        const o = at16(Math.floor((qx - GRID_MIN) / CELL), Math.floor((qz - GRID_MIN) / CELL), gridRow(qx, qy, qz));
        c.a = idAt(o, 0);
        c.b = idAt(o, 1);
        if (c.a) c.a += shift;
        if (c.b) c.b += shift;
      }
      return c;
    }
    c.yard = true;
    for (const G of grids) {
      const i = Math.floor((x - G.x0) / CELL_K), k = Math.floor((z - G.z0) / CELL_K);
      if (i < 0 || i >= G.nx || k < 0 || k >= G.nz) continue;
      const o = atK(G, i, k, G.gridRow(x, y, z));
      c.a = idAt(o, 0);
      c.b = idAt(o, 1);
      c.yard = c.a + c.b === 0;
      if (c.a === NO_LAMP || y >= G.top) c.a = c.b = 0;
      return c;
    }
    if (gar) {
      const i = Math.floor((x - gar.x0) / CELL_K), k = Math.floor((z - gar.z0) / CELL_K);
      if (i >= 0 && i < gar.nx && k >= 0 && k < gar.nz) {
        const id = idAt(garO(i, k), 0);
        if (id && y < idAt(garO(i, k), 1) * 0.001 - 10) {
          c.a = id;
          c.yard = false;
        }
      }
    }
    return c;
  }

  return { meta, houses, lamps, switches, panels, meters, units, grid, W: ATLAS_W, H: ATLAS_H, grids, gar, zones, off20, cellAt, outs: lamps.filter((l) => l.out).length + OUTS_MORE };
}

// ---------------------------------------------------------------- the constants of the shader
const gl = (v) => { const s = String(+(+v).toFixed(5)); return /[.e]/.test(s) ? s : `${s}.0`; };
/** The column of lamp_data with the zones (COLUMNS in lamps.gd). */
const ZONES_AT = 10;
const vec4s = (name, rects) => `const vec4 ${name}[${rects.length}] = {${rects.map((r) => `vec4(${r.map(gl).join(', ')})`).join(', ')}};`;

/**
 * The zones of one building stand one after the other in the list: { from, to, x0, z0, x1, z1, top }, a box round the zones `from` to `to` − 1. A point
 * out of a box is in none of them, also when it moves by `FACE_K` and `out` along its normal.
 */
export function zoneBoxes(list) {
  const out = [];
  list.forEach((Z, i) => {
    let b = out.at(-1);
    if (b?.part !== Z.part) out.push(b = { part: Z.part, from: i, to: i, x0: Infinity, z0: Infinity, x1: -Infinity, z1: -Infinity, top: -Infinity });
    const more = Z.out + FACE_K + 0.01;
    b.to = i + 1;
    b.top = Math.max(b.top, Z.top + 0.01);
    for (const [u, v] of [[0, 0], [Z.w, 0], [0, Z.l], [Z.w, Z.l]]) {
      const x = Z.ox + u * Z.c - v * Z.s, z = Z.oz + u * Z.s + v * Z.c;
      b.x0 = Math.min(b.x0, x - more); b.x1 = Math.max(b.x1, x + more);
      b.z0 = Math.min(b.z0, z - more); b.z1 = Math.max(b.z1, z + more);
    }
  });
  return out;
}

const SQUARE = 10, near = (v) => +(+v).toFixed(5);      // m
/**
 * What `lamp_cell` reads of the zones, as rows of 4 numbers for column ZONES_AT of lamp_data (lamps.gd): first the squares of the ground, each with the
 * zones `from` to `to` − 1 of the boxes that touch it, then 4 rows for each zone. { x0, z0, nx, nz, rows }
 */
export function zoneTable(list) {
  const boxes = zoneBoxes(list), low = (k) => SQUARE * Math.floor(Math.min(...boxes.map((b) => b[k])) / SQUARE) - 1, x0 = low('x0'), z0 = low('z0');
  const many = (k, from) => Math.floor((Math.max(...boxes.map((b) => b[k])) - from) / SQUARE) + 1, nx = many('x1', x0), nz = many('z1', z0), rows = [];
  for (let z = 0; z < nz; z++) for (let x = 0; x < nx; x++) {
    const [ax, az] = [x0 + x * SQUARE, z0 + z * SQUARE], hit = boxes.filter((b) => b.x0 - 0.01 < ax + SQUARE && b.x1 + 0.01 > ax && b.z0 - 0.01 < az + SQUARE && b.z1 + 0.01 > az);
    rows.push(hit.length ? [Math.min(...hit.map((b) => b.from)), Math.max(...hit.map((b) => b.to)), 0, 0] : [0, 0, 0, 0]);
  }
  for (const Z of list) rows.push([Z.ox, Z.oz, Z.c, Z.s].map(near), [Z.w, Z.l, 1 / Z.cell, Z.out].map(near), [Z.cuts[0], Z.cuts[1], Z.top, 0].map(near), [Z.u0, Z.v0, Z.nx, 0]);
  return { x0, z0, nx, nz, rows };
}

/** world/lamp_rules.gdshaderinc: which lamps shine on a point (the twin of `cellAt`), what the bodies of the houses hide. */
export function rules({ houses, grids, gar, zones, off20 }) {
  const k20 = houses[2], in16 = `(g.x >= 0.0 && g.x < ${GRID_W}.0 && g.y >= 0.0 && g.y < ${GRID_H}.0)`;
  const to20 = (p) => `vec3((${p}.x - ${gl(k20.x)}) * ${gl(k20.cos)} - (${p}.z - ${gl(k20.z)}) * ${gl(k20.sin)}, ${p}.y - ${gl(k20.y)}, (${p}.x - ${gl(k20.x)}) * ${gl(k20.sin)} + (${p}.z - ${gl(k20.z)}) * ${gl(k20.cos)})`;
  const cell = (G) => `
	g = (w - vec2(${gl(G.x0)}, ${gl(G.z0)})) * ${gl(1 / CELL_K)};
	if (g.x >= 0.0 && g.x < ${G.nx}.0 && g.y >= 0.0 && g.y < ${G.nz}.0) {      // house ${G.key}
		bool stair = false;
		for (int i = 0; i < ${G.rules.length}; i++) {
			vec4 r = STAIRS${G.key}[i];
			if (p.x > r.x && p.x < r.y && p.z > r.z && p.z < r.w) stair = true;
		}
		int row = ${G.slabs.map((s, i) => `(p.y >= (stair ? ${gl(G.cuts[i])} : ${gl(s)}) ? 1 : 0)`).join(' + ')};
		ab = lamp_ids(ivec2(${G.u0} + int(g.y), int(g.x) + row * ${G.nx}));
		yard = ab.x + ab.y < 0.5;
		if (ab.x > ${NO_LAMP - 0.5} || p.y >= ${gl(G.top)}) ab = vec2(0.0);
		return ab;
	}`;
  const behind = (G) => {
    const b = G.body, [y0, y1] = G.bodyY, all = [Math.min(...b.map((r) => r[0])), Math.min(...b.map((r) => r[1])), Math.max(...b.map((r) => r[2])), Math.max(...b.map((r) => r[3]))];
    return `
	s = lamp_span(a, b, vec3(${gl(all[0])}, ${gl(y0)}, ${gl(all[1])}), vec3(${gl(all[2])}, ${gl(y1)}, ${gl(all[3])}));      // house ${G.key}
	if (s.x < s.y && s.x < 1.0 && s.y > 0.0) {
		bool into = false;
		for (int i = 0; i < ${b.length}; i++) {
			vec4 r = BODY${G.key}[i];
			s = lamp_span(a, b, vec3(r.x, ${gl(y0)}, r.y), vec3(r.z, ${gl(y1)}, r.w));
			if (s.x >= s.y) continue;
			if (s.x <= 0.0 && s.y > 0.0) {      // the light is in the house
				into = false;
				break;
			}
			if (s.x < 1.0) into = true;
		}
		if (into) return true;
	}`;
  };
  const T = zoneTable(zones.list), at = (row) => `texelFetch(lamp_data, ivec2(${ZONES_AT}, ${row}), 0)`;
  return `// Made by tools/lamp_rules.mjs from k16_meta.json and kvartal.json. Do not edit.
const float OFF20 = ${gl(off20)};
${grids.map((G) => vec4s(`STAIRS${G.key}`, G.rules)).join('\n')}
${grids.map((G) => vec4s(`BODY${G.key}`, G.body)).join('\n')}
const vec3 BODY_LO = vec3(${BODY16.slice(0, 3).map(gl).join(', ')});
const vec3 BODY_HI = vec3(${BODY16.slice(3).map(gl).join(', ')});

vec2 lamp_ids(ivec2 at) {
	vec4 c = floor(texelFetch(lamp_grid, at, 0) * 255.0 + 0.5);
	return vec2(c.r + c.g * 256.0, c.b + c.a * 256.0);
}

// The 2 lamps (row of lamp_data + 1, 0 = none) that shine on the game point p with the normal n. yard = the open air.
vec2 lamp_cell(vec3 p, vec3 n, out bool yard) {
	yard = true;
	p += n * ${gl(FACE_K)};      // a door or a ceiling lies exactly on the border of 2 cells: without it each pixel took another room
	// The zones are data and no code: tables and boxes in each program took NVIDIA a tenth of the first visit. A square of the ground
	// knows its zones: a loop over all ${zones.list.length} for each pixel took 50 of 70 ms in the open country in Firefox.
	if (lamp_places > 0) {
		ivec2 square = ivec2(floor((p.xz - vec2(${gl(T.x0)}, ${gl(T.z0)})) / ${gl(SQUARE)}));
		if (square.x >= 0 && square.y >= 0 && square.x < ${T.nx} && square.y < ${T.nz}) {
			vec2 some = ${at(`square.y * ${T.nx} + square.x`)}.xy;
			int last = ${T.nx * T.nz} + 4 * int(some.y);
			for (int i = ${T.nx * T.nz} + 4 * int(some.x); i < last; i += 4) {
				vec4 place = ${at('i')}, size = ${at('i + 1')};
				vec2 d = p.xz + n.xz * size.w - place.xy, q = vec2(d.x * place.z + d.y * place.w, d.y * place.z - d.x * place.w);
				if (q.x < 0.0 || q.y < 0.0 || q.x >= size.x || q.y >= size.y) continue;
				vec4 cuts = ${at('i + 2')};
				if (p.y > cuts.z) continue;
				ivec3 grid = ivec3(${at('i + 3')}.xyz);
				ivec2 c = ivec2(q * size.z);
				vec2 ids = lamp_ids(ivec2(grid.x + c.y, grid.y + c.x + ((p.y > cuts.x ? 1 : 0) + (p.y > cuts.y ? 1 : 0)) * grid.z));
				if (ids.x + ids.y > 0.5) { yard = false; return ids; }
			}
		}
	}
	if (lamp_places == 1) return vec2(0.0);
	vec2 q = p.xz, g = (q - ${gl(GRID_MIN)}) * ${gl(1 / CELL)}, ab = vec2(0.0);
	float shift = 0.0, y = p.y;
	bool own = ${in16};
	if (!own) {      // house 20: the point in the frame of house 16
		vec3 f = ${to20('p')};
		q = f.xz;
		y = f.y;
		g = (q - ${gl(GRID_MIN)}) * ${gl(1 / CELL)};
		own = ${in16};
		shift = OFF20;
	}
	if (own) {
		yard = q.y < 0.16 || q.y > 9.64 || q.x < 0.16 || q.x > 63.84;
		if (y < ${gl(ATTIC)}) {
			float xw = mod(q.x, 16.0);
			bool stair = xw > 6.4 && xw < 9.6 && q.y < 4.9;
			float row = stair ? clamp(floor((y + 0.6) / ${gl(FH)}) + 1.0, 0.0, 6.0) : (y < -0.11 ? 0.0 : min(6.0, floor((y + 0.11) / ${gl(FH)}) + 1.0));
			ab = lamp_ids(ivec2(int(g.x), int(g.y) + int(row) * ${GRID_H}));
			ab += shift * step(vec2(0.5), ab);
		}
		return ab;
	}
	vec2 w = p.xz;${grids.map(cell).join('')}
	vec3 s = p + n * ${gl(GAR_OUT)};      // the garages: their walls are thinner than a cell
	g = (s.xz - vec2(${gl(gar.x0)}, ${gl(gar.z0)})) * ${gl(1 / CELL_K)};
	if (g.x >= 0.0 && g.x < ${gar.nx}.0 && g.y >= 0.0 && g.y < ${gar.nz}.0) {
		vec2 c = lamp_ids(ivec2(${gar.u0} + int(g.y), int(g.x)));
		if (c.x > 0.5 && s.y < c.y * 0.001 - 10.0) {
			ab.x = c.x;
			yard = false;
		}
	}
	return ab;
}

// The part of the segment from a to b in the box: (t of the entry, t of the exit).
vec2 lamp_span(vec3 a, vec3 b, vec3 lo, vec3 hi) {
	vec3 d = b - a;
	d = mix(d, vec3(1e-4), lessThan(abs(d), vec3(1e-4)));
	vec3 t0 = (lo - a) / d, t1 = (hi - a) / d, tn = min(t0, t1), tf = max(t0, t1);
	return vec2(max(max(tn.x, tn.y), tn.z), min(min(tf.x, tf.y), tf.z));
}
// The body of a house is between the light a and the surface b. A light in a house hides nothing behind that house.
bool lamp_behind(vec3 a, vec3 b) {
	vec2 s = lamp_span(a, b, BODY_LO, BODY_HI);
	if (s.x < s.y && s.x > 0.0 && s.x < 1.0) return true;
	s = lamp_span(${to20('a')}, ${to20('b')}, BODY_LO, BODY_HI);
	if (s.x < s.y && s.x > 0.0 && s.x < 1.0) return true;${grids.map(behind).join('')}
	return false;
}
`;
}

/** The answer of the worker for lamps.gd. */
export function buildLamps(meta, kv) {
  const p = lampPlan(meta, kv), pack = createPack(), xyz = (v) => [v.x, v.y, v.z];
  const reach = (l) => {      // the rooms that a hole reaches (lights.js inRoom): boxes in the frame of the house
    const H = p.houses[l.h], plan = H.plan;
    if (l.out || plan.gar || plan.whole) return null;
    return { lo: plan.floor(l.li), hi: plan.top(l.li), rooms: l.rooms };
  };
  return pack.finish({
    kinds: LAMP_KINDS, w: p.W, h: p.H, grid: pack.add(p.grid), off20: p.off20, outs: p.outs,
    houses: p.houses.map(({ id, x, y, z, yaw }) => ({ id, x, y, z, yaw })),
    lamps: p.lamps.map((l) => ({ h: l.h, k: l.k, at: l.at, pos: xyz(l.pos), yaw: l.yaw, li: l.li, stair: l.stair, column: l.column, sec: String(l.sec ?? ''), out: l.out, dead: l.dead, apt: l.apt, sky: l.sky, bounce: l.bounce,
      blinker: l.blinker, meter: l.meter, reach: reach(l), kv: l.kv?.map(({ Z, r, lo, hi }) => ({ ox: Z.ox, oz: Z.oz, c: Z.c, s: Z.s, x0: Z.x0, y0: Z.y0, r, lo, hi })) ?? null })),
    switches: p.switches, panels: p.panels, meters: p.meters.map(({ h, apt }) => ({ h, apt })), units: p.units,
    grids: p.grids.map((G) => ({ x0: G.x0, z0: G.z0, nx: G.nx, nz: G.nz, u0: G.u0, rules: G.rules, cuts: G.cuts, slabs: G.slabs, top: G.top })),
    gar: { x0: p.gar.x0, z0: p.gar.z0, nx: p.gar.nx, nz: p.gar.nz, u0: p.gar.u0 },
    boxes: p.meta.gar.gates.map((g) => ({ lamp: g.lamp, q: g.q, y: g.y })),
    zones: p.zones.list.map((Z) => ({ ox: Z.ox, oz: Z.oz, c: Z.c, s: Z.s, w: Z.w, l: Z.l, cell: Z.cell, cuts: Z.cuts, top: Z.top, nx: Z.nx, u0: Z.u0, v0: Z.v0 })), zmin: p.zones.min, zmax: p.zones.max, zone_rows: pack.add(new Float32Array(zoneTable(p.zones.list).rows.flat())),
  });
}
