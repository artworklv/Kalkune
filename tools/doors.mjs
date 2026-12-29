#!/usr/bin/env bun
// The doors that a zombie can break, for the server (data/doors.json there): it has no walls of its own, so it needs the place, the
// size and the strength of each leaf (server: src/game/breach.rs).
//   doors.mjs <directory of the d_<i>_<j>.glb of web/tiles.json> <doors.json of the server>      (after `models.mjs native`)
// Output: { site: [row or null for each door of the site], town: { "<key>": row } }, row = [x, y of the threshold, z, along x, along z, width,
// height, blows, 0 wood, 1 steel or 2 a gate that
// only opens, its angle when it is open], the place in the middle of the closed leaf.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { basename, dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import INDEX from '../web/tiles.json';
import { blowsOf, forced } from '../web/src/doorKinds.js';
import { matrixOf, place } from '../web/src/readFlat.js';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const [from, to] = process.argv.slice(2);
const round = (v) => Math.round(v * 1000) / 1000;

function site() {
  const file = readFileSync(join(ROOT, 'build/site/models')), { doors } = JSON.parse(file.subarray(4, 4 + file.readUInt32LE(0)).toString());
  return doors.map((d) => {
    const blows = blowsOf(d.kind, d.steel);
    if (!blows) return null;
    const [lo, hi] = d.box, wide = hi[0] - lo[0] > hi[2] - lo[2] ? 0 : 2, m = matrixOf({ rotation: d.quat, translation: d.at });
    const [x, y, z] = place(m, (lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2), a = place(m, 0, 0, 0), b = place(m, wide ? 0 : 1, 0, wide ? 1 : 0);
    return [x, y, z, b[0] - a[0], b[2] - a[2], hi[wide] - lo[wide], hi[1] - lo[1], blows, forced(d.kind) ? 2 : +d.steel, d.open].map(round);
  });
}

function town() {
  const out = {};
  for (const [name, mark] of Object.entries(INDEX.files).filter(([n]) => n.startsWith('detail/d_'))) {
    const file = readFileSync(join(from, basename(name)));
    if (!createHash('sha256').update(file).digest('hex').startsWith(mark.split(' ')[0])) throw new Error(`${name} is not the file of tiles.json`);
    const doc = JSON.parse(file.subarray(20, 20 + file.readUInt32LE(12)).toString()), node = doc.nodes.find((n) => n.name === 'detail_extras');
    for (const h of (node ? JSON.parse(node.extras.json).houses : null) ?? []) h.doors.forEach((d, k) => {
      const steel = d.style === 'metal', gate = d.style === 'gate', blows = blowsOf(gate ? 'gate' : d.ext ? 'entrance' : d.style === 'padded' ? 'apt_door' : 'door', steel), c = Math.cos(d.yaw), s = -Math.sin(d.yaw);
      out[h.id * 1024 + k] = [d.at[0] + c * d.w / 2, d.at[1], d.at[2] + s * d.w / 2, c, s, d.w, d.h, blows, gate ? 2 : +steel, d.open].map(round);
    });
  }
  return out;
}

const doors = { site: site(), town: town() }, line = (r) => JSON.stringify(r);
writeFileSync(to, `{"site":[\n${doors.site.map(line).join(',\n')}\n],"town":{\n${Object.entries(doors.town).map(([k, r]) => `"${k}":${line(r)}`).join(',\n')}\n}}\n`);
console.log(doors.site.filter(Boolean).length, 'doors of the site,', Object.keys(doors.town).length, 'of the territory');
