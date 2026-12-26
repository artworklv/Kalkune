// The solid site for the tests of the ways: the triangles round house 16, the doors, the places of the players and of the zombies.
import { buildSite } from '../src/site.js';

const NEAR = 75;      // m round house 16

export async function siteWorld(dir) {
  const file = (n) => Bun.file(`${dir}/${n}`), meta = await file('k16_meta.json').json();
  const out = await buildSite(await file('k16.glb').arrayBuffer(), await file('kvartal.glb').arrayBuffer(), meta, await file('kvartal.json').json());
  const size = new DataView(out).getUint32(0, true), base = (4 + size + 3) & ~3, doc = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, size)));
  const { spawn } = meta, near = (x, z) => Math.hypot(x - spawn.x, z - spawn.z) < NEAR;
  const bodies = doc.collision.map((c) => {
    const f = new Float32Array(out, base + c.faces[0], c.faces[1] / 4), keep = [];
    for (let i = 0; i < f.length; i += 9) if (near(f[i], f[i + 2]) || near(f[i + 3], f[i + 5]) || near(f[i + 6], f[i + 8])) keep.push(...f.subarray(i, i + 9));
    return new Float32Array(keep);
  }).filter((f) => f.length);
  const doors = doc.doors.map((d, id) => ({ ...d, id })).filter((d) => near(d.at[0], d.at[2]) && d.kind !== 'hatch' && d.kind !== 'lift');
  return { bodies, doors, samples: places(meta) };
}

/** The player in the yard, in a flat of the 3rd floor and in the basement; the zombies in the yard and in rooms of the same section. */
function places(meta) {
  const s = meta.spawn, yard = [], room = (lvl) => meta.levels[lvl].rooms.filter((r) => r.sec === 'B').map((r) => [(r.X0 + r.X1) / 2, meta.levels[lvl].z, (r.Y0 + r.Y1) / 2]);
  for (let r = 6; r <= 40; r += 8.5) for (let a = 0; a < 8; a++) yard.push([s.x + r * Math.cos(a * 0.785 + r), s.y, s.z + r * Math.sin(a * 0.785 + r)]);
  const some = (l, n) => l.filter((_, i) => i % n === 0), flat = meta.levels.F3.rooms.find((r) => r.sec === 'B' && r.apt);
  return [
    { player: [s.x, s.y, s.z], from: [...yard, ...some(room('F1'), 2), ...some(room('F2'), 3)] },
    { player: [(flat.X0 + flat.X1) / 2, meta.levels.F3.z, (flat.Y0 + flat.Y1) / 2], from: [...some(yard, 4), ...some(room('F1'), 3), ...some(room('F3'), 2), ...some(room('F5'), 4), ...some(room('B1'), 3)] },
    { player: room('B1')[0], from: [...some(yard, 4), ...some(room('B1'), 1), ...some(room('F2'), 4)] },
  ];
}
