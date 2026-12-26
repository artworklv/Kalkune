#!/usr/bin/env bun
// Writes game/world/lamp_rules.gdshaderinc. Run it after a change of the lamps, rooms or places of the houses (the test
// web/test/lamps.test.mjs fails when the file is old).
import { lampPlan, rules } from '../web/src/lamps.js';
const file = (n) => Bun.file(new URL(`../models/${n}`, import.meta.url)).json();
await Bun.write(new URL('../game/world/lamp_rules.gdshaderinc', import.meta.url), rules(lampPlan(await file('k16_meta.json'), await file('kvartal.json'))));
