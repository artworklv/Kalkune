// The way of the zombies to a player (zombieNav.js of the old game, in a worker): a flow field. A search (Dijkstra) goes out from the feet of the player over the
// floors that a body can walk on; each place knows the next place toward him. All zombies that this page simulates
// hunt its own player, so one field is enough for all of them.
//
// The places are made when the search reaches them: a grid of CELL m, more than one floor above each other. A place is
// the floor under the middle of its cell; where a wall is near, the place moves aside (a doorway is narrower than the
// grid). They stay in the memory until a hole or a crater changes them (`forget`). The work of a frame has a limit.

export const CELL = 0.5;
const RANGE = 55;             // m of way: farther zombies walk straight (zombies.js)
const FAR = 110, ENOUGH = 20000;      // … but round a player on an upper floor there are few places up to there: the search goes on to the street
const JUMP = 12;              // m: the player cannot walk this far while a field is in the making
const REACH = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]];
const key = (i, k, y) => ((i + 8192) * 16384 + (k + 8192)) * 512 + Math.round(y * 2) + 200;

/**
 * @param {object} probe   the world:
 *   floor(x, y, z) -> the height of the floor under y + 1 and over y - 0.7, or null
 *   stand(x, y, z, out) -> true if a body can stand on the floor y at (x, z); `out` = [x, z], moved away from a wall
 *   open(a, b) -> true if no wall is between 2 places ({ x, y, z })
 *   door(a, b) -> the door leaf between them, or null
 *   shut(door) -> true while it stops a body
 *   cost(door) -> m that a shut one is worth: the time until they broke it
 *   wall(a, b) -> the sandbag wall between them, or null: a step over it is a link too, up to 3 cells long, and `shut` and `cost` take it as a door
 */
export function createNav(probe) {
  const places = new Map();        // key -> place, or null = nobody can stand there
  let front = null, back = null;   // { gen, heap, done, x, y, z }
  let gen = 0, sampled = 0, px = 0, pz = 0;
  const _at = [0, 0];

  function place(i, k, near) {
    const x = (i + 0.5) * CELL, z = (k + 0.5) * CELL;
    const y = probe.floor(x, near, z);
    if (y === null) return null;
    const id = key(i, k, y);
    let p = places.get(id);
    if (p !== undefined) return p;
    sampled++;
    _at[0] = x; _at[1] = z;
    p = probe.stand(x, y, z, _at) ? { i, k, x: _at[0], y, z: _at[1], links: null, g: [0, 0], d: [Infinity, Infinity], to: [null, null], door: [null, null], set: [0, 0] } : null;
    places.set(id, p);
    return p;
  }

  // The places beside `p` from which a body walks to `p`: [place, length, door]
  function links(p) {
    if (p.links) return p.links;
    const out = [], free = new Map();
    for (const [di, dk] of REACH) {
      // a diagonal only past two open sides: nobody cuts a corner
      if (di && dk && !(free.get(`${di},0`) && free.get(`0,${dk}`))) continue;
      const q = place(p.i + di, p.k + dk, p.y);
      if (!q || Math.abs(q.y - p.y) > 0.6 || !probe.open(q, p) || probe.wall(q, p)) {
        if (!di !== !dk) over(p, di, dk, out);
        continue;
      }
      const door = probe.door(q, p);
      if (!door) free.set(`${di},${dk}`, true);
      if (door && di && dk) continue;
      out.push([q, Math.hypot(q.x - p.x, q.y - p.y, q.z - p.z), door]);
    }
    return (p.links = out);
  }

  // The first place behind a sandbag wall in this direction
  function over(p, di, dk, out) {
    for (let n = 1; n <= 3; n++) {
      const q = place(p.i + n * di, p.k + n * dk, p.y);
      if (!q || Math.abs(q.y - p.y) > 0.6) continue;
      const wall = probe.wall(q, p);
      if (!wall && n > 1) return;
      if (!wall) continue;
      if (probe.open(q, p) && !probe.door(q, p)) out.push([q, Math.hypot(q.x - p.x, q.y - p.y, q.z - p.z), wall]);
      return;
    }
  }

  function push(heap, d, p) {
    let i = heap.length;
    heap.push([d, p]);
    while (i > 0) {
      const u = (i - 1) >> 1;
      if (heap[u][0] <= d) break;
      heap[i] = heap[u];
      i = u;
    }
    heap[i] = [d, p];
  }
  function pop(heap) {
    const top = heap[0], last = heap.pop();
    if (heap.length) {
      let i = 0;
      for (;;) {
        let c = 2 * i + 1;
        if (c >= heap.length) break;
        if (c + 1 < heap.length && heap[c + 1][0] < heap[c][0]) c++;
        if (heap[c][0] >= last[0]) break;
        heap[i] = heap[c];
        i = c;
      }
      heap[i] = last;
    }
    return top;
  }

  // A field uses one of 2 slots of each place (`g`, `d`, `to`, `door`, `set`): the old one serves until the new one is done.
  function begin(x, y, z) {
    const slot = front ? 1 - front.slot : 0;
    const f = { slot, gen: ++gen, heap: [], done: false, n: 0, x, y, z };
    const i0 = Math.floor(x / CELL), k0 = Math.floor(z / CELL);
    for (let r = 0; r <= 2 && !f.heap.length; r++) {
      for (let i = i0 - r; i <= i0 + r; i++) for (let k = k0 - r; k <= k0 + r; k++) {
        const p = place(i, k, y);
        if (p) offer(f, p, Math.hypot(p.x - x, p.z - z), null, null);
      }
    }
    if (!f.heap.length) f.done = true;
    return f;
  }
  function offer(f, p, d, to, door) {
    const s = f.slot;
    if (p.g[s] === f.gen && p.d[s] <= d) return;
    p.g[s] = f.gen;
    p.d[s] = d;
    p.to[s] = to;
    p.door[s] = door;
    push(f.heap, d, p);
  }
  function run(f, until, now) {
    const s = f.slot;
    while (f.heap.length) {
      const [d, p] = pop(f.heap);
      if (d > p.d[s] || p.set[s] === f.gen) continue;
      p.set[s] = f.gen;
      f.n++;
      if (d > (f.n < ENOUGH ? FAR : RANGE)) continue;
      for (const [q, len, door] of links(p)) offer(f, q, d + len + (door && probe.shut(door) ? probe.cost(door) : 0), p, door);
      if (now() >= until) return;
    }
    f.done = true;
  }

  // a field to a place that the player left at one stroke (a new life, a car) leads nowhere
  const near = (f) => f && Math.hypot(f.x - px, f.z - pz) < JUMP;
  const settled = (f, p) => (near(f) && p.set[f.slot] === f.gen ? f.slot : -1);
  return {
    /** The player stands at (x, y, z): goes on with the search for at most `ms`. True = there is more to do. */
    update(x, y, z, ms, now = () => performance.now()) {
      const until = now() + ms;
      px = x; pz = z;
      if (back && !near(back)) back = null;
      if (!back) {
        const old = front;
        if (old && Math.hypot(x - old.x, z - old.z) < 0.7 && Math.abs(y - old.y) < 0.7 && !old.stale) return false;
        back = begin(x, y, z);
      }
      run(back, until, now);
      if (back.done) {
        // a player on a car or in the air stands on no place: the last field stays
        if (back.heap.length || places.size) front = back;
        back = null;
      }
      return !!back;
    },
    /**
     * The way from (x, y, z): the next places toward the player, `most` of them: [[x, y, z, door, left]], `door` = the door on the
     * way there or null, `left` = the m from there. Empty = not in the field.
     */
    way(x, y, z, most = 12) {
      const i0 = Math.floor(x / CELL), k0 = Math.floor(z / CELL), out = [];
      let best = null, slot = -1, bestD = Infinity;
      for (let i = i0 - 1; i <= i0 + 1; i++) for (let k = k0 - 1; k <= k0 + 1; k++) {
        const p = this.at(i, k, y);
        if (!p) continue;
        // the finished field first; the one in the making has the ways near the player
        let s = settled(front, p);
        if (s < 0) s = settled(back, p);
        if (s < 0) continue;
        const d = p.d[s] + 1.5 * Math.hypot(p.x - x, p.z - z);
        if (d >= bestD) continue;
        // not a place behind a wall or behind a closed door: the way through the door goes over the place before it
        const from = { x, y, z }, door = probe.door(from, p);
        if ((door && probe.shut(door)) || (Math.hypot(p.x - x, p.z - z) >= 0.3 && !probe.open(from, p)) || probe.wall(from, p)) continue;
        best = p; slot = s; bestD = d;
      }
      if (!best) return out;
      // at the end of the old field, and the player is gone from there: straight to him
      const f = slot === front?.slot && best.g[slot] === front.gen ? front : back;
      if (best.d[slot] < 1 && Math.hypot(f.x - px, f.z - pz) > 1.5) return out;
      let p = best, door = null;
      // at the place already: the next one; the door between them counts
      if (best.to[slot] && Math.hypot(best.x - x, best.z - z) < 0.45) { door = best.door[slot]; p = best.to[slot]; }
      while (p && out.length < most) {
        out.push([p.x, p.y, p.z, door, p.d[slot]]);
        door = p.door[slot];
        p = p.to[slot];
      }
      return out;
    },
    /** The place of the cell (i, k) whose floor is at the height y (0.6 m more or less), or null. */
    at(i, k, y) {
      const b = Math.round(y * 2);
      for (const o of [0, 1, -1]) {
        const p = places.get(((i + 8192) * 16384 + (k + 8192)) * 512 + b + o + 200);
        if (p && Math.abs(p.y - y) <= 0.6) return p;
      }
      return null;
    },
    /** The world changed in the box x0..x1, z0..z1 (a hole, a crater, a tile that came): these places are made again. */
    forget(x0, z0, x1, z1) {
      for (const [id, p] of places) {
        const x = p ? p.x : (Math.floor(Math.floor(id / 512) / 16384) - 8192 + 0.5) * CELL;
        const z = p ? p.z : (Math.floor(id / 512) % 16384 - 8192 + 0.5) * CELL;
        if (x >= x0 - 1 && x <= x1 + 1 && z >= z0 - 1 && z <= z1 + 1) places.delete(id);
        else if (p && x >= x0 - 2 && x <= x1 + 2 && z >= z0 - 2 && z <= z1 + 2) p.links = null;
      }
      back = null;
      if (front) front.stale = true;
    },
    /** The same places, but a door on a way changed: the next search is a new one. */
    renew() { back = null; if (front) front.stale = true; },
    clear() { places.clear(); front = back = null; },
    stats: () => ({ places: places.size, sampled, busy: !!back }),
  };
}
