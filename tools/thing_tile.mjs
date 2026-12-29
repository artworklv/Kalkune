#!/usr/bin/env bun
// A tile with only the things of the streets, for the tests of the game (game/tests/thing_road.gd):
//   thing_tile.mjs <file>      reads {"yf_picket": [[x, y, z, yaw], ...], ...} from the file and writes the tile there
import { readFileSync, writeFileSync } from 'node:fs';
import { createPack } from '../web/src/pack.js';
import { thingsOf } from '../web/src/territory/thingKinds.js';
import { packInstances, packThings } from '../web/src/territory/things.js';

const file = process.argv[2], lists = [[JSON.parse(readFileSync(file, 'utf8')), null]];
const pack = createPack(), { entries, numbers } = packInstances(pack, lists);
writeFileSync(file, new Uint8Array(pack.finish({ entries, surfaces: [], solids: [], things: packThings(pack, thingsOf(lists), lists, numbers, [], { x0: -128, z0: -128, size: 256 }) })));
