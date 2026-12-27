// The detailed houses of a tile (`houses` of detail_extras) as runs: hundreds of houses with thousands of rooms are too much JSON for one frame.

/**
 * `list`: [id, first room, first pane (in the whole territory), kind, y0, eaves, top, box (4), rect (5), first room, rooms, first pane, panes, first
 * door, doors, first chunk, chunks]; `rooms`: [name, kind, chunk, lamp kind, lamp (3), has a lamp, sky, y, height, rect (4), has a rect, switch (5; a normal of 0 = none)];
 * `roofs` (only when a house has more than one): [house, middle x, z, yaw, length, width, eaves];
 * `panes`: [middle (3), axis x, z, width, height, room]; `doors`: [hinge (3), yaw, width, height, thickness, open angle, colour (3), style, outside, chunk, room];
 * `chunks`: [number, box (6)]. The texts are numbers in `words`.
 */
export function packHouses(pack, houses, bases) {
  const words = [], number = new Map();
  const word = (s) => { const t = s ?? ''; if (!number.has(t)) { number.set(t, words.length); words.push(t); } return number.get(t); };
  const list = [], rooms = [], panes = [], doors = [], chunks = [], roofs = [];
  for (const h of houses) {
    const base = bases.get(h.id);
    if (!base) continue;
    list.push(h.id, ...base, word(h.kind), h.y0, h.ye, h.top, ...h.box, ...h.rect, rooms.length / 21, h.rooms.length, panes.length / 8, h.panes.length, doors.length / 15, h.doors.length, chunks.length / 7, h.chunks.length);
    for (const r of h.parts ?? []) roofs.push(h.id, ...r);
    for (const r of h.rooms) {
      rooms.push(word(r.name), word(r.kind), r.c ?? -1, word(r.k), ...(r.lamp ?? [0, 0, 0]), +!!r.lamp, r.sky ?? 0.2, r.y ?? 0, r.h ?? 2.5, ...(r.r ?? [0, 0, 0, 0]), +!!r.r, ...(r.sw ?? [0, 0, 0, 0, 0]));
    }
    for (const p of h.panes) panes.push(...p.c, p.u[0], p.u[2], p.w, p.h, p.room ?? -1);
    for (const d of h.doors) doors.push(...d.at, d.yaw, d.w, d.h, d.t, d.open, ...(d.tint ?? [1, 1, 1]), word(d.style), +!!d.ext, d.c, d.rooms?.find((r) => r >= 0) ?? 0);
    for (const c of h.chunks) chunks.push(c.c, ...c.box);
  }
  const f = (a) => pack.add(Float32Array.from(a));
  return { words, list: f(list), rooms: f(rooms), panes: f(panes), doors: f(doors), chunks: f(chunks), ...(roofs.length && { roofs: f(roofs) }) };
}
