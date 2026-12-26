import { expect, test } from 'bun:test';
import { existsSync } from 'node:fs';
import { lampPlan, rules } from '../src/lamps.js';

const models = new URL('../../models/', import.meta.url), here = existsSync(new URL('k16_meta.json', models));
const json = (name) => Bun.file(new URL(name, models)).json();

test.skipIf(!here)('the shader rules of the lamps are the rules of the plan (tools/lamp_rules.mjs)', async () => {
  const plan = lampPlan(await json('k16_meta.json'), await json('kvartal.json'));
  expect(await Bun.file(new URL('../../game/world/lamp_rules.gdshaderinc', import.meta.url)).text()).toBe(rules(plan));
});
