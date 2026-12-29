#!/usr/bin/env bun
// Copies what the page needs of the squads from the server repository: the lines (data/barks.json) and, of each strongpoint, the crate, the
// yaw of the front and the free side for the cart (data/works.json, data/squads.json). Run it after a change of these files.
//   squad_data.mjs ../kalkune-16-server
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const GAME = join(dirname(dirname(fileURLToPath(import.meta.url))), 'game'), from = process.argv[2];
if (!from) { console.error('usage: bun tools/squad_data.mjs <directory of the server>'); process.exit(1); }
const read = (name) => Bun.file(join(from, 'data', name)).json();
const [works, squads] = [await read('works.json'), await read('squads.json')];
await Bun.write(join(GAME, 'menu/lang/barks.json'), Bun.file(join(from, 'data/barks.json')));
const rows = Object.entries(works.sectors).map(([id, s]) => {
  const yaw = s.posts[0][3], [x, , z] = s.crate, [ex, , ez] = s.entry[0];
  // new people come from one side: the cart stands on the other one
  const side = (ex - x) * Math.cos(yaw) - (ez - z) * Math.sin(yaw) > 0.5 ? -1 : 1;
  return `"${id}":{"crate":${JSON.stringify(s.crate)},"yaw":${yaw},"side":${side}}`;
});
const o = squads.order;
await Bun.write(join(GAME, 'folk/strongpoints.json'), `{"ammo":${squads.ammo},"order_r":${o.r},"order_s":${o.wait_s},"crate_r":${o.crate_r},"pay":${o.pay},"rounds":${o.rounds},\n"sectors":{\n${rows.join(',\n')}\n}}\n`);
console.log(`${rows.length} strongpoints`);
