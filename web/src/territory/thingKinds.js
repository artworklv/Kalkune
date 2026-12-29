// What stands along the streets of the territory and breaks: the panels and posts of the fences, gates and wickets, lamp
// posts, poles, signs, signals, bins, benches, bollards (game/territory/things.gd). Pure functions: things.js packs
// their numbers for the game.
//
// A thing is one or more rows of the instances of a tile (`inst` of its extras), and its number is the cell of 12.5 cm
// of its place: the middle of a panel or of an opening, else the foot. The server has the same rule (game/things.rs):
// it needs no list, and a tile that is built again keeps the numbers of what did not move.

const X0 = -4352, Z0 = -2304, CELLS = 8;       // `tiles` of town_meta.json

export const thingId = (x, z) => Math.floor((x - X0) * CELLS) * 65536 + Math.floor((z - Z0) * CELLS);

/**
 * The strength of a thing. `e` = the energy that a car loses when it goes through (kJ; a car of 1100 kg has 5 kJ at
 * 11 km/h, 150 kJ at 60 km/h, 500 kJ at 109 km/h); a slower one is stopped. `hp` = the bullet damage that fells it
 * (0 = bullets do not). `blast` = the part of the radius of a blast that fells it. `kg` = of a body that falls.
 * `thru` = bullets fly through.
 */
export const CLASSES = {
  wire: { e: 0.6, hp: 220, blast: 0.4, kg: 8, surface: 'metal', thru: true },
  mesh: { e: 1.5, hp: 320, blast: 0.55, kg: 20, surface: 'metal', thru: true },
  rail: { e: 2, hp: 260, blast: 0.55, kg: 25, surface: 'wood', thru: true },
  picket: { e: 2.5, hp: 240, blast: 0.8, kg: 35, surface: 'wood' },
  sheet: { e: 5, hp: 640, blast: 0.8, kg: 40, surface: 'metal' },
  brick: { e: 1500, hp: 0, blast: 0.45, kg: 400, surface: 'brick' },
  concrete: { e: 1500, hp: 0, blast: 0.45, kg: 500, surface: 'concrete' },
  post_wood: { e: 1.5, hp: 300, blast: 0.6, kg: 12, surface: 'wood' },
  post_steel: { e: 3, hp: 0, blast: 0.55, kg: 12, surface: 'metal' },
  lamp_steel: { e: 60, hp: 0, blast: 0.4, kg: 180, surface: 'metal' },
  lamp_wood: { e: 80, hp: 0, blast: 0.4, kg: 250, surface: 'wood' },
  lamp_concrete: { e: 150, hp: 0, blast: 0.35, kg: 700, surface: 'concrete' },
  sign: { e: 3, hp: 240, blast: 0.7, kg: 15, surface: 'metal' },
  signal: { e: 60, hp: 0, blast: 0.45, kg: 200, surface: 'metal' },
  barrier: { e: 8, hp: 400, blast: 0.6, kg: 60, surface: 'metal' },
  bin: { e: 1.2, hp: 200, blast: 0.8, kg: 30, surface: 'metal' },
  bench: { e: 4, hp: 400, blast: 0.65, kg: 40, surface: 'wood' },
  bollard: { e: 25, hp: 0, blast: 0.35, kg: 90, surface: 'concrete' },
  cabinet: { e: 30, hp: 0, blast: 0.55, kg: 120, surface: 'metal' },
  // the loose things of the fields and yards (game/territory/loose.gd): no vehicle breaks them, it pushes them by their mass
  barrel: { e: 0, hp: 0, blast: 1, kg: 22, surface: 'metal' },
  crate: { e: 0, hp: 0, blast: 1, kg: 30, surface: 'wood' },
  tyres: { e: 0, hp: 0, blast: 1, kg: 45, surface: 'soft' },
  frame: { e: 0, hp: 0, blast: 1, kg: 60, surface: 'metal' },
  planks: { e: 0, hp: 0, blast: 1, kg: 65, surface: 'wood' },
  iron: { e: 0, hp: 0, blast: 1, kg: 110, surface: 'metal' },
  trough: { e: 0, hp: 0, blast: 1, kg: 120, surface: 'metal' },
  sacks: { e: 0, hp: 0, blast: 1, kg: 120, surface: 'soft' },
  cart: { e: 0, hp: 0, blast: 1, kg: 180, surface: 'wood' },
  hay: { e: 0, hp: 0, blast: 1, kg: 240, surface: 'soft' },
  harrow: { e: 0, hp: 0, blast: 1, kg: 350, surface: 'metal' },
  logs: { e: 0, hp: 0, blast: 1, kg: 400, surface: 'wood' },
  haystack: { e: 0, hp: 0, blast: 1, kg: 450, surface: 'soft' },
  ring: { e: 0, hp: 0, blast: 1, kg: 600, surface: 'concrete' },
  seeder: { e: 0, hp: 0, blast: 1, kg: 650, surface: 'metal' },
  wreck: { e: 0, hp: 0, blast: 1, kg: 900, surface: 'metal' },
  trailer: { e: 0, hp: 0, blast: 1, kg: 950, surface: 'metal' },
  tractor: { e: 0, hp: 0, blast: 1, kg: 1800, surface: 'metal' },
};

// ---- the parts of detail_street.py and detail_yard.py: m, the ground = y 0
export const PANEL = 2.5, GATE = 3.2, WICKET = 1.0;
/** A wicket stands open in the rows of a tile, turned by this much from its fence (detail_street.py `_fence_run`). */
export const AJAR = -1.35;
const OPEN = 1.5;                                 // rad: an open leaf, into the yard
// kind of the fence -> [class of a panel, of a gate, of a post, height, half thickness, half width of a post, the depth z0..z1 of a post]
const FENCES = {
  picket: ['picket', 'picket', 'post_wood', 1.3, 0.06, 0.05, 0.055, 0.16],
  sheet: ['sheet', 'sheet', 'post_steel', 1.8, 0.06, 0.03, 0.058, 0.125],
  chainlink: ['mesh', 'mesh', 'post_steel', 1.5, 0.05, 0.03, 0.018, 0.085],
  concrete: ['concrete', 'sheet', 'concrete', 2.0, 0.09, 0.09, -0.11, 0.11],
  brick_posts: ['picket', 'picket', 'brick', 1.5, 0.06, 0.2, -0.2, 0.2],
  wall: ['concrete', 'sheet', 'concrete', 1.6, 0.1, 0.18, -0.18, 0.18],
  rail: ['rail', 'rail', 'post_wood', 1.1, 0.05, 0.06, -0.06, 0.06],
  wire: ['wire', 'rail', 'post_wood', 1.2, 0.04, 0.045, -0.045, 0.045],
};
const FENCE_PART = /^(fence|yf|post|yp|gate|yg|wicket|yw)_(picket|sheet|chainlink|concrete|brick_posts|wall|rail|wire)(?:_|$)/;
// the other parts: [class, box, ...more boxes]
const PARTS = {
  // the base tile (build_town.py)
  pole: ['lamp_concrete', [-0.16, 0, -0.16, 0.16, 9, 0.16]],
  sign: ['sign', [-0.05, 0, -0.05, 0.05, 2.6, 0.05]],
  barrier: ['barrier', [-0.2, 0, -0.2, 0.2, 1.1, 0.2], [-0.05, 1.1, -0.05, 0.05, 6, 0.05]],
  // the detail layer
  road_sign: ['sign', [-0.04, 0, -0.04, 0.04, 2.75, 0.04]],
  signal: ['signal', [-0.3, 0, -0.3, 0.3, 4.9, 0.3]],
  km_post: ['bollard', [-0.08, 0, -0.08, 0.08, 1.6, 0.08]],
  old_pole: ['lamp_wood', [-0.14, 0, -0.12, 0.14, 7.4, 0.33]],
  bin: ['bin', [-0.27, 0, -0.23, 0.27, 0.62, 0.23]],
  bench: ['bench', [-0.58, 0, -0.25, 0.59, 0.86, 0.24]],
  yt_clothes_line: ['post_wood', [-2.45, 0, -0.05, -2.35, 2, 0.05], [2.35, 0, -0.05, 2.45, 2, 0.05]],
  yt_bench: ['bench', [-0.8, 0, -0.2, 0.8, 0.86, 0.19]],
  hydrant: ['bollard', [-0.12, 0, -0.12, 0.12, 0.62, 0.12]],
  pasture_fence: ['rail', [-3.05, 0, -0.08, 3.05, 1.2, 0.12]],
  scarecrow: ['post_wood', [-0.1, 0, -0.1, 0.1, 1.95, 0.1]],
  pasture_gate: ['rail', [-0.08, 0, -0.08, 0.08, 1.4, 0.08], [3.02, 0, -0.08, 3.18, 1.4, 0.08]],
};
// what lies loose: [class, box, ...more boxes], the boxes of `COL` in detail_field_props.py and detail_yard_props.py, or round the
// mesh where the generator has none. All else in the fields stays where it is: wells, foundations, silage pits, towers, huts, heaps, stumps.
const LOOSE = {
  barrel: ['barrel', [-0.27, 0, -0.27, 0.27, 0.87, 0.27]],
  crate: ['crate', [-0.32, 0, -0.23, 0.32, 0.4, 0.23]],
  tyres: ['tyres', [-0.42, 0, -0.42, 0.42, 0.43, 0.42]],
  goal: ['frame', [-1.56, 0, -0.06, -1.45, 2, 0.06], [1.45, 0, -0.06, 1.56, 2, 0.06], [-1.45, 1.9, -0.06, 1.45, 2, 0.06]],
  feeder: ['frame', [-0.95, 0, -0.5, 0.95, 1.6, 0.5]],
  planks: ['planks', [-1.2, 0, -0.35, 1.2, 0.22, 0.4]],
  bench_log: ['planks', [-1.1, 0, -0.17, 1.1, 0.42, 0.17]],
  gearbox: ['iron', [-0.6, 0, -0.2, 0.7, 0.38, 0.5]],
  engine_cover: ['iron', [-0.6, 0, -0.5, 1.3, 0.3, 0.45]],
  trough: ['trough', [-1.1, 0, -0.42, 1.1, 0.62, 0.42]],
  sacks: ['sacks', [-0.55, 0, -0.2, 0.75, 0.6, 0.6]],
  cart: ['cart', [-1.05, 0, -1.35, 1.05, 1.05, 1.35]],
  hay_roll: ['hay', [-0.6, 0, -0.62, 0.6, 1.3, 0.62]],
  harrow: ['harrow', [-1.65, 0, -0.85, 1.65, 0.5, 0.6]],
  log_pile: ['logs', [-1.0, 0, -0.5, 1.0, 0.85, 0.5]],
  haystack: ['haystack', [-1.35, 0, -1.35, 1.35, 2.2, 1.35]],
  concrete_ring: ['ring', [-0.55, 0, -0.55, 0.55, 0.84, 0.55], [1.1, 0, -0.35, 2.2, 1.0, 0.9]],
  seeder: ['seeder', [-2.05, 0, -0.45, 2.05, 1.27, 0.45]],
  trailer_wreck: ['trailer', [-1.2, 0, -2.1, 1.2, 1.45, 2.05]],
  tractor_wreck: ['tractor', [-1.05, 0, -1.1, 1.05, 2.4, 0.5], [-0.8, 0, 0.5, 0.8, 1.44, 2.2]],
  yt_barrel: ['barrel', [-0.27, 0, -0.27, 0.27, 0.87, 0.27]],
  yt_beehive: ['crate', [-0.27, 0, -0.27, 0.27, 0.9, 0.27]],
  yt_grill: ['crate', [-0.38, 0, -0.19, 0.38, 0.8, 0.19]],
  yt_flower_tyre: ['tyres', [-0.4, 0, -0.4, 0.4, 0.4, 0.4]],
  yt_swing: ['frame', [-1.1, 0, -0.5, -1.0, 2.0, 0.5], [1.0, 0, -0.5, 1.1, 2.0, 0.5], [-1.0, 1.9, -0.05, 1.0, 2.0, 0.05]],
  yt_dog_house: ['planks', [-0.55, 0, -0.43, 0.55, 0.85, 0.43]],
  yt_compost: ['planks', [-0.78, 0, -0.68, 0.78, 0.8, 0.68]],
  yt_cold_frame: ['planks', [-1.2, 0, -0.6, 1.2, 0.36, 0.6]],
  yt_table: ['planks', [-0.7, 0, -0.4, 0.7, 0.74, 0.4], [-0.7, 0, 0.6, 0.7, 0.44, 0.84], [-0.7, 0, -0.84, 0.7, 0.44, -0.6]],
  yt_scrap: ['iron', [-0.85, 0, -0.75, 0.9, 0.5, 0.75]],
  yt_bath_tub: ['trough', [-0.8, 0, -0.34, 0.8, 0.56, 0.34]],
  yt_timber_pile: ['logs', [-2.0, 0, -0.6, 2.0, 0.42, 0.6]],
  yt_woodpile: ['logs', [-1.5, 0, -0.4, 1.5, 1.45, 0.4]],
  yt_concrete_rings: ['ring', [-1.12, 0, -0.52, 0.02, 1.2, 0.55], [0.04, 0, -0.5, 1.12, 0.6, 0.58]],
  yt_trailer: ['trailer', [-0.9, 0, -0.75, 0.9, 0.8, 0.75]],
  yt_car_old: ['wreck', [-1.86, 0, -0.76, 1.86, 0.88, 0.76], [-0.5, 0.88, -0.66, 0.85, 1.36, 0.66]],
  yt_car_lada: ['wreck', [-2.0, 0, -0.8, 2.0, 0.88, 0.8], [-0.5, 0.88, -0.7, 1.0, 1.38, 0.7]],
  yt_tractor: ['tractor', [-1.45, 0, -0.6, 1.2, 1.15, 0.76]],
};
const known = new Map();
/**
 * How the part `name` breaks, or null: { kind: 'panel' | 'post' | 'gate' | 'wicket' | 'thing' | 'loose', c (class), boxes }. `brk` = `brk` of
 * the extras of a tile, the new parts of a generator: { name: { c, box } }.
 */
export function partOf(name, brk = null) {
  const own = brk?.[name];
  if (own) return CLASSES[own.c] ? { kind: 'thing', c: own.c, boxes: [own.box] } : null;
  let p = known.get(name);
  if (p !== undefined) return p;
  p = null;
  const f = FENCE_PART.exec(name);
  if (f) {
    const [panel, gate, post, h, t, w, z0, z1] = FENCES[f[2]];
    if (f[1] === 'fence' || f[1] === 'yf') p = { kind: 'panel', c: panel, boxes: [[0, -0.3, -t, PANEL, h, t]] };
    else if (f[1] === 'post' || f[1] === 'yp') p = { kind: 'post', c: post, boxes: [[-w, -0.3, z0, w, h, z1]] };
    else if (f[1] === 'gate' || f[1] === 'yg') p = { kind: 'gate', c: gate, boxes: [[0.05, 0.05, -0.03, GATE / 2, h, 0.095], [GATE / 2, 0.05, -0.03, GATE - 0.05, h, 0.095]] };
    else p = { kind: 'wicket', c: gate, boxes: [[0.05, 0.05, -0.03, WICKET - 0.03, h, 0.095]] };
  } else if (PARTS[name]) p = { kind: 'thing', c: PARTS[name][0], boxes: PARTS[name].slice(1) };
  else if (LOOSE[name]) p = { kind: 'loose', c: LOOSE[name][0], boxes: LOOSE[name].slice(1) };
  known.set(name, p);
  return p;
}

/** The frame of a row [x, y, z, yaw, s, sx, sy, sz, rise] (detail_street.py `inst_frame`): p -> game point; `turn` = more yaw. */
export function frameOf(row, turn = 0) {
  const [x, y, z, yaw, s = 1, sx = 1, sy = 1, sz = 1, rise = 0] = row;
  const c = Math.cos(yaw + turn), n = Math.sin(yaw + turn), X = s * sx, Y = s * sy, Z = s * sz;
  return { c, n, X, Y, Z, rise, at: (px, py, pz) => [x + c * X * px + n * Z * pz, y + rise * X * px + Y * py, z - n * X * px + c * Z * pz] };
}

/**
 * The things of a tile: `lists` = [[inst, brk], ...], `inst` = part -> rows. Each: { id, c, kind, x, y, z (the foot), yaw, h, r (its reach in the plane), parts: [[part,
 * row, the index of its list], ...], boxes: [[8 corners x, y, z], ...], leaves } and for a gate or a wicket (its boxes are doors, not walls) `gate: true`.
 * Two rows in one cell are one thing: they fall together.
 */
export function thingsOf(lists) {
  const all = new Map();
  for (const [layer, [inst, brk]] of lists.entries()) {
    for (const [name, rows] of Object.entries(inst ?? {})) {
      const part = partOf(name, brk);
      if (!part) continue;
      rows.forEach((row, i) => {
        const closed = part.kind === 'wicket' ? -AJAR : 0;
        const f = frameOf(row, closed);
        const mid = part.kind === 'panel' ? PANEL / 2 : part.kind === 'gate' ? GATE / 2 : part.kind === 'wicket' ? WICKET / 2 : 0;
        const [x, y, z] = f.at(mid, 0, 0);
        const id = thingId(x, z), h = Math.max(...part.boxes.map((b) => b[4])) * f.Y;
        let t = all.get(id);
        if (!t) all.set(id, t = { id, c: part.c, kind: part.kind, x, y, z, yaw: row[3] + closed, h, r: 0, parts: [], boxes: [] });
        else if (CLASSES[part.c].e > CLASSES[t.c].e) { t.c = part.c; if (t.kind === 'loose') t.kind = part.kind; }
        t.parts.push([name, i, layer]);
        if (part.kind === 'gate' || part.kind === 'wicket') {
          t.gate = true;
          t.r = Math.max(t.r, 1.6 * mid * f.X);             // where its leaves swing
        } else {
          for (const b of part.boxes) {
            const k = corners(f, b);
            t.boxes.push(k);
            for (let q = 0; q < 12; q += 3) t.r = Math.max(t.r, Math.hypot(k[q] - t.x, k[q + 2] - t.z));
          }
        }
      });
    }
  }
  return [...all.values()];
}
/** The 8 corners of a box in the frame `f`: the 4 low ones round the box, then the 4 above them. */
function corners(f, [x0, y0, z0, x1, y1, z1]) {
  const out = [];
  for (const y of [y0, y1]) for (const [x, z] of [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]) out.push(...f.at(x, y, z));
  return out;
}

/** The leaves of a gate or a wicket at their row: hinge (part frame), rest and open angle, box. */
export const leavesOf = (part) => (part.kind === 'gate'
  ? [{ hinge: 0, open: -OPEN, box: part.boxes[0] }, { hinge: GATE, open: OPEN, box: part.boxes[1] }]
  : [{ hinge: 0, open: -OPEN, box: part.boxes[0] }]);      // wider than in the rows: the leaf would stand 0.2 m in the way of a body
/** A gate is closed until a player opens it, a wicket stands open. */
export const restOf = (kind) => (kind === 'wicket' ? 1 : 0);

const PAD = 0.13;              // m: the old boxes of the generator are a little larger than those here
/**
 * The test for the triangles that the generator made for the things in its own collision mesh (`col__st_*`): true when the 3 corners
 * lie in the box of one thing. They go: the walls of a felled fence must not stay.
 */
export function ownWalls(lists) {
  const cells = new Map(), key = (x, z) => Math.floor(x / 4) * 100003 + Math.floor(z / 4);
  for (const [inst, brk] of lists) {
    for (const [name, rows] of Object.entries(inst ?? {})) {
      const part = partOf(name, brk);
      if (!part) continue;
      for (const row of rows) {
        const f = frameOf(row, part.kind === 'wicket' ? -AJAR : 0);
        const boxes = part.kind === 'gate' ? [[0, 0, -0.1, GATE, part.boxes[0][4], 0.1]] : part.boxes;
        for (const b of boxes) {
          const e = { f, b, x: row[0], y: row[1], z: row[2] }, c = corners(f, b);
          const xs = [0, 3, 6, 9].map((k) => c[k]), zs = [2, 5, 8, 11].map((k) => c[k]);
          for (let i = Math.floor((Math.min(...xs) - PAD) / 4); i <= Math.floor((Math.max(...xs) + PAD) / 4); i++) {
            for (let j = Math.floor((Math.min(...zs) - PAD) / 4); j <= Math.floor((Math.max(...zs) + PAD) / 4); j++) {
              const k = key(i * 4 + 2, j * 4 + 2);
              if (!cells.has(k)) cells.set(k, []);
              cells.get(k).push(e);
            }
          }
        }
      }
    }
  }
  const holds = ({ f, b, x, y, z }, px, py, pz) => {
    const dx = px - x, dz = pz - z, u = f.c * dx - f.n * dz, w = f.n * dx + f.c * dz, v = py - y - f.rise * u;
    return u > b[0] * f.X - PAD && u < b[3] * f.X + PAD && w > b[2] * f.Z - PAD && w < b[5] * f.Z + PAD && v > b[1] * f.Y - 0.6 && v < b[4] * f.Y + 0.25;
  };
  return (pos, a, b, c) => {
    for (const e of cells.get(key(pos[a * 3], pos[a * 3 + 2])) ?? []) {
      if ([a, b, c].every((q) => holds(e, pos[q * 3], pos[q * 3 + 1], pos[q * 3 + 2]))) return true;
    }
    return false;
  };
}
