#!/usr/bin/env bun
// Copies what the page shows of the commanders of the horde from the server repository (data/commanders.json): the name, the habit and its
// counter in three languages. Run it after a change of that file. Their lines on the radio are in game/menu/lang/commander_lines.json.
//   commanders.mjs ../kalkune-16-server
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const TO = join(dirname(dirname(fileURLToPath(import.meta.url))), 'game/menu/lang/commanders.json'), from = process.argv[2];
if (!from) { console.error('usage: bun tools/commanders.mjs <directory of the server>'); process.exit(1); }
const { commanders } = await Bun.file(join(from, 'data/commanders.json')).json();
await Bun.write(TO, `${JSON.stringify(Object.fromEntries(commanders.map(({ id, name, habit, counter }) => [id, { name, habit, counter }])), null, 1)}\n`);
console.log(`${commanders.length} commanders`);
