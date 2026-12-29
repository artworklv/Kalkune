// The ways of the zombies, away from the thread of the game: the page and, for headless Godot, a process of Bun run this same
// code. The game sends the solid bodies and the doors round its player (`world`), what changes, and each time that it
// needs ways the places of its zombies (`ways`).
import { createNav } from './nav.js';
import { createSolids } from './solids.js';

const BODY_R = 0.27;             // m: the capsule of a body that passes a doorway
const ASK_MS = 6;                // ms of an answer for the search; the rest runs between the questions
const DOOR_CELL = 2;
const DOOR_COST = 5;            // m: a shut door until the game says what it stands
const MOST = 12;                 // places of a way: about 6 m

const bytes = (text) => { const b = atob(text), out = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) out[i] = b.charCodeAt(i); return new Float32Array(out.buffer); };

export function createWays() {
  const solids = createSolids(), doors = new Map(), doorCells = new Map();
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
  const nav = createNav({
    floor(x, y, z) {
      const d = solids.ray(x, y + 1, z, 0, -1, 0, 1.75);
      return d < 1.75 ? y + 1 - d : null;
    },
    stand(x, y, z, out) {
      for (let n = 0; n < 3; n++) {
        const r = solids.capsule(out[0], y + 0.7, y + 1.35, out[1], BODY_R);
        if (!r || r.depth < 0.02) return true;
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
    shut,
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
    /** `add` [[id, base64 of the triangles]], `drop` [id], `doors` [[id, basis, origin, box from, box to]], `turn` [[id, angle, target, gone, m that it is worth while it is shut]], `away` [id of a door]. */
    world({ add = [], drop = [], doors: leaves = [], turn = [], away = [] }) {
      const changed = [];
      for (const id of drop) changed.push(solids.drop(id));
      for (const [id, data] of add) changed.push(solids.drop(id), solids.add(id, bytes(data)));
      for (const b of changed) if (b) nav.forget(...b);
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
    /** `p` = the player, `z` = [id, x, y, z, …]. For each zombie: id, n, then n × (x, y, z, door or −1, m that are left). */
    ways({ p, z, ms = ASK_MS }) {
      at = p;
      nav.update(p[0], p[1], p[2], ms);
      const out = [];
      for (let i = 0; i < z.length; i += 4) {
        const way = nav.way(z[i + 1], z[i + 2], z[i + 3], MOST);
        out.push(z[i], way.length);
        for (const [x, y, k, door, left] of way) out.push(x, y, k, door ? door.id : -1, left);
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
