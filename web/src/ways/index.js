// The ways of the zombies, away from the thread of the game: the page and, for headless Godot, a process of Bun run this same
// code. The game sends the solid bodies and the doors round its player (`world`), what changes, and each time that it
// needs ways the places of its zombies (`ways`).
import { createNav } from './nav.js';
import { createSolids } from './solids.js';

const BODY_R = 0.27;             // m: the capsule of a body that passes a doorway
const ASK_MS = 6;                // ms of an answer for the search; the rest runs between the questions
const DOOR_CELL = 2;
const DOOR_COST = 5;            // m: a shut door until the game says what it stands
const WALL = 0.16 + BODY_R;     // m from the middle line of a sandbag wall to the middle of a body beside it
const MOST = 12;                 // places of a way: about 6 m

const bytes = (text) => { const b = atob(text), out = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) out[i] = b.charCodeAt(i); return new Float32Array(out.buffer); };

export function createWays() {
  const solids = createSolids(), doors = new Map(), doorCells = new Map(), walls = new Map();
  let at = null;

  const shut = (d) => !d.gone && d.target === 0 && Math.abs(d.angle) < 0.5;
  /** The door leaf on the line a → b at the height `h` over the feet: its middle plane in the closed pose, whatever its state. */
  function doorBetween(a, b, h = 1) {
    const list = doorCells.get(`${Math.floor((a.x + b.x) / 2 / DOOR_CELL)},${Math.floor((a.z + b.z) / 2 / DOOR_CELL)}`);
    if (!list) return null;
    const y = a.y + h;
    for (const d of list) {
      if (y < d.y0 || y > d.y1) continue;
      // the line in the frame of the leaf
      const [ox, oy, oz] = d.o, [X, Y, Z] = d.m, l = (p) => [(p.x - ox) * X[0] + (y - oy) * X[1] + (p.z - oz) * X[2], (p.x - ox) * Y[0] + (y - oy) * Y[1] + (p.z - oz) * Y[2], (p.x - ox) * Z[0] + (y - oy) * Z[1] + (p.z - oz) * Z[2]];
      const p = l(a), q = l(b), s = (d.mid - p[d.thin]) / (q[d.thin] - p[d.thin]);
      if (!(s > 0 && s <= 1)) continue;      // a place in the doorway: only one of its two steps goes through the leaf
      let t0 = 0, t1 = 1;
      for (let c = 0; c < 3 && t0 <= t1; c++) {
        if (c === d.thin) continue;
        const v = q[c] - p[c];
        if (Math.abs(v) < 1e-9) { if (p[c] < d.lo[c] || p[c] > d.hi[c]) t1 = -1; continue; }
        const u = (d.lo[c] - p[c]) / v, w = (d.hi[c] - p[c]) / v;
        t0 = Math.max(t0, Math.min(u, w));
        t1 = Math.min(t1, Math.max(u, w));
      }
      if (t0 <= s && s <= t1) return d;
    }
    return null;
  }
  /** Calls `fn(wall, leg)` for the walls whose box is within `r` of the box of a and b, and as high as a body there. */
  function wallsNear(ax, az, bx, bz, y, r, fn) {
    const x0 = Math.min(ax, bx) - r, x1 = Math.max(ax, bx) + r, z0 = Math.min(az, bz) - r, z1 = Math.max(az, bz) + r;
    for (const w of walls.values()) {
      if (w.box[0] > x1 || w.box[2] < x0 || w.box[1] > z1 || w.box[3] < z0 || w.top < y + 0.45 || w.y > y + 1.2) continue;
      for (const l of w.legs) if (fn(w, l)) return;
    }
  }
  /** The sandbag wall whose middle line the step a → b crosses. */
  function wallBetween(a, b) {
    if (!walls.size) return null;
    let out = null;
    wallsNear(a.x, a.z, b.x, b.z, Math.min(a.y, b.y), 0, (w, [x0, z0, x1, z1]) => {
      const ex = x1 - x0, ez = z1 - z0, dx = b.x - a.x, dz = b.z - a.z, den = dx * ez - dz * ex;
      if (Math.abs(den) < 1e-9) return false;
      const s = ((x0 - a.x) * ez - (z0 - a.z) * ex) / den, t = ((x0 - a.x) * dz - (z0 - a.z) * dx) / den;
      if (s >= 0 && s <= 1 && t >= 0 && t <= 1) out = w;
      return !!out;
    });
    return out;
  }
  /** The way out of the nearest wall: `out` = [x, z] moves; false = it is too deep in it. */
  function besideWalls(y, out) {
    let free = true;
    if (walls.size) wallsNear(out[0], out[1], out[0], out[1], y, WALL, (w, [x0, z0, x1, z1]) => {
      const ex = x1 - x0, ez = z1 - z0, t = Math.min(1, Math.max(0, ((out[0] - x0) * ex + (out[1] - z0) * ez) / (ex * ex + ez * ez)));
      const x = out[0] - x0 - ex * t, z = out[1] - z0 - ez * t, d = Math.hypot(x, z);
      if (d >= WALL - 1e-4) return false;
      if (d < WALL - 0.25) return !(free = false);
      out[0] += x / d * (WALL - d);
      out[1] += z / d * (WALL - d);
      return false;
    });
    return free;
  }
  const nav = createNav({
    floor(x, y, z) {
      const d = solids.ray(x, y + 1, z, 0, -1, 0, 1.75);
      return d < 1.75 ? y + 1 - d : null;
    },
    stand(x, y, z, out) {
      for (let n = 0; n < 3; n++) {
        let r = solids.capsule(out[0], y + 0.7, y + 1.35, out[1], BODY_R);
        if (!r || r.depth < 0.02) return besideWalls(y, out) && (r = solids.capsule(out[0], y + 0.7, y + 1.35, out[1], BODY_R), !r || r.depth < 0.05);
        if (n === 2 || r.depth > 0.24 || Math.abs(r.y) > 0.6) return false;
        out[0] += r.x * (r.depth + 0.01);
        out[1] += r.z * (r.depth + 0.01);
      }
      return false;
    },
    open(a, b) {
      const x = b.x - a.x, y = b.y - a.y, z = b.z - a.z, len = Math.hypot(x, y, z);
      return len < 0.01 || solids.ray(a.x, a.y + 0.85, a.z, x / len, y / len, z / len, len) >= len - 1e-3;
    },
    door: doorBetween,
    wall: wallBetween,
    shut: (d) => !!d.legs || shut(d),
    cost: (d) => d.cost,
  });

  function addDoor([id, m, o, lo, hi]) {
    const d = { id, m: [m.slice(0, 3), m.slice(3, 6), m.slice(6, 9)], o, lo, hi, angle: 0, target: 0, gone: false, cost: DOOR_COST, y0: Infinity, y1: -Infinity, thin: hi[0] - lo[0] < hi[2] - lo[2] ? 0 : 2 };
    d.mid = (lo[d.thin] + hi[d.thin]) / 2;
    d.cells = [];
    let x0 = Infinity, z0 = Infinity, x1 = -Infinity, z1 = -Infinity;
    for (let c = 0; c < 8; c++) {
      const p = [c & 1 ? hi[0] : lo[0], c & 2 ? hi[1] : lo[1], c & 4 ? hi[2] : lo[2]], w = [0, 1, 2].map((a) => o[a] + p[0] * m[a] + p[1] * m[3 + a] + p[2] * m[6 + a]);
      x0 = Math.min(x0, w[0]); x1 = Math.max(x1, w[0]); z0 = Math.min(z0, w[2]); z1 = Math.max(z1, w[2]);
      d.y0 = Math.min(d.y0, w[1]); d.y1 = Math.max(d.y1, w[1]);
    }
    if (doors.has(id)) return;
    doors.set(id, d);
    for (let i = Math.floor((x0 - 0.5) / DOOR_CELL); i <= Math.floor((x1 + 0.5) / DOOR_CELL); i++) for (let k = Math.floor((z0 - 0.5) / DOOR_CELL); k <= Math.floor((z1 + 0.5) / DOOR_CELL); k++) {
      const c = `${i},${k}`;
      if (!doorCells.has(c)) doorCells.set(c, []);
      doorCells.get(c).push(d);
      d.cells.push(c);
    }
    d.box = [x0, z0, x1, z1];
  }
  /** The tile of a door went away; when it comes again, its doors have new numbers. */
  function dropDoor(id) {
    const d = doors.get(id);
    if (!doors.delete(id)) return;
    for (const c of d.cells) {
      const left = doorCells.get(c).filter((o) => o !== d);
      if (left.length) doorCells.set(c, left);
      else doorCells.delete(c);
    }
    nav.forget(...d.box);
  }

  const OPS = {
    /** `add` [[id, base64 of the triangles]], `drop` [id], `doors` [[id, basis, origin, box from, box to]], `turn` [[id, angle, target, gone, m that it is worth while it is shut]], `away` [id of a door],
     *  `walls` [[id, m that it is worth, y, top, x0, z0, x1, z1 of each leg]], `fell` [id of a wall]. */
    world({ add = [], drop = [], doors: leaves = [], turn = [], away = [], walls: rows = [], fell = [] }) {
      const changed = [];
      for (const id of drop) changed.push(solids.drop(id));
      for (const [id, data] of add) changed.push(solids.drop(id), solids.add(id, bytes(data)));
      for (const b of changed) if (b) nav.forget(...b);
      for (const id of fell) if (walls.has(id)) { nav.forget(...walls.get(id).box); walls.delete(id); }
      for (const [id, cost, y, top, ...at] of rows) {
        const was = walls.get(id), same = was && was.top === top && was.y === y && was.at.every((v, i) => v === at[i]);
        if (same) { was.cost = cost; nav.renew(); continue; }
        const legs = [];
        for (let i = 0; i < at.length; i += 4) legs.push(at.slice(i, i + 4));
        const xs = at.filter((_, i) => !(i & 1)), zs = at.filter((_, i) => i & 1);
        const w = { id, cost, y, top, at, legs, box: [Math.min(...xs), Math.min(...zs), Math.max(...xs), Math.max(...zs)] };
        walls.set(id, w);
        nav.forget(...w.box);
      }
      leaves.forEach(addDoor);
      away.forEach(dropDoor);
      for (const [id, angle, target, gone, cost = DOOR_COST] of turn) {
        const d = doors.get(id);
        if (!d) continue;
        // another way can be the shorter one now
        if (shut(d) !== shut({ target, angle, gone })) nav.renew();
        Object.assign(d, { angle, target, gone, cost });
      }
      return new Float32Array(0);
    },
    /** `p` = the player, `z` = [id, x, y, z, …]. For each zombie: id, n, then n × (x, y, z, door, or −1, or −2 − a wall, m that are left). */
    ways({ p, z, ms = ASK_MS }) {
      at = p;
      nav.update(p[0], p[1], p[2], ms);
      const out = [];
      for (let i = 0; i < z.length; i += 4) {
        const way = nav.way(z[i + 1], z[i + 2], z[i + 3], MOST);
        out.push(z[i], way.length);
        for (const [x, y, k, door, left] of way) out.push(x, y, k, !door ? -1 : door.legs ? -2 - door.id : door.id, left);
      }
      return new Float32Array(out);
    },
    clear() { nav.clear(); at = null; return new Float32Array(0); },
  };
  return {
    ask: (question) => OPS[question.op](question).buffer,
    /** Goes on with the search between the questions. True = there is more to do. */
    work: (ms) => at !== null && nav.update(at[0], at[1], at[2], ms),
    nav, solids, doorBetween, stats: () => ({ ...nav.stats(), ...solids.stats(), doors: doors.size }),
  };
}
