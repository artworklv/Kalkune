#!/usr/bin/env bun
// Writes world.json: what the bot and `map_find` need of the server repository. Run it after a change of PROTO, of data/points.json, data/roads.json,
// data/places.json, data/base_cars.json, data/heaves.json or data/horde.json there.
//   bun tools/mcp/world_data.mjs ../kalkune-16-server
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const from = process.argv[2];
if (!from) { console.error('usage: bun tools/mcp/world_data.mjs <directory of the server>'); process.exit(1); }
const read = (name) => JSON.parse(readFileSync(join(from, name), 'utf8')), dm = (v) => Math.round(v * 10), cm = (v) => Math.round(v * 100);
const points = read('data/points.json'), places = read('data/places.json'), site = read('data/ground.json');

// how many doors, panes, lamps, switches, panels, meters and curtains each house has: `n` of `join` (tools/join.mjs of the server)
const n = points.houses.flatMap((h) => ['doors', 'panes', 'lamps', 'switches', 'panels', 'meters', 'curtains'].map((k) => {
  const count = h.ranges?.[k] ? h.ranges[k][1] - h.ranges[k][0] : 0;
  return k === 'panes' ? (h.extra_panes ?? []).reduce((sum, [a, b]) => sum + b - a, count) : count;
}));

// places with a known height: [x dm, z dm, y cm, ...]
const ground = [];
for (let j = 0; j < site.nz; j += 4) for (let i = 0; i < site.nx; i += 4) ground.push(dm(site.x0 + i * site.cell), dm(site.z0 + j * site.cell), Math.round((site.y ?? site.h ?? site.rows.flat())[j * site.nx + i] / 10));
const groups = new Set();
for (const [x, z, y, , , , group] of read('data/horde.json').ways) if (!groups.has(group)) { groups.add(group); ground.push(x, z, y); }

const world = {
  proto: Number(readFileSync(join(from, 'src/proto.rs'), 'utf8').match(/const PROTO: u16 = (\d+);/)[1]),
  n,
  // metres; a house = a circle [x, z, r, ground], houses that a model of its own replaced are not there
  houses: read('data/town_houses.json').filter((h) => h[2] > 0).map(([x, z, r, y]) => [Math.round(x), Math.round(z), Math.round(r), Math.round(y * 10) / 10]),
  // [from, to, points]: the room beside the way is only for the car with supplies
  roads: read('data/roads.json').roads.map((r) => r.slice(0, 3)),
  foot: read('tests/data/foot.json').ways,
  ground,
  places: [
    ...places.names.map((p) => [p.name.en, 'place', p.p[0], null, p.p[1]]),
    ...places.calls.map((p) => [p.name.en, 'call', ...p.p]),
    ...places.nests.map((p) => [p.name.en, 'nest', ...p.p]),
    ...points.shops.map(([x, z], i) => [`dealer ${i} (shop ${i})`, 'shop', x, null, z]),
    ...points.btrs.map(([x, y, z], i) => [`home of BTR ${i}`, 'btr', x, y, z]),
    ...points.cars.map(([x, z], i) => [`home of car ${i}`, 'car', x, null, z]),
  ],
  base_cars: Object.fromEntries(Object.entries(read('data/base_cars.json').sectors).map(([id, list]) => [id, list.map((c) => c.slice(0, 3))])),
  brute: read('data/heaves.json').clips.filter((c) => c.kind === 1).map(({ do: act, f, side, at, yaw }) => ({ act, f, side, at, yaw })),
};
const lines = Object.entries(world).map(([k, v]) => `${JSON.stringify(k)}:${JSON.stringify(v)}`);
await Bun.write(join(import.meta.dir, 'world.json'), `{\n${lines.join(',\n')}\n}\n`);
console.log(`protocol ${world.proto}, ${world.roads.length} roads, ${world.houses.length} houses, ${ground.length / 3} heights, ${world.places.length} places`);
