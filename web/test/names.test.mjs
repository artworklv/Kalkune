// The build of the page says nothing when a script asks for a pictogram that does not exist: an empty icon at each
// person of the yard. So the names in the scripts are checked here.
import { expect, test } from 'bun:test';
import { join } from 'node:path';

const GAME = join(import.meta.dir, '../../game'), json = (f) => Bun.file(join(GAME, f)).json();
const scripts = [];
for (const f of new Bun.Glob('**/*.gd').scanSync(GAME)) if (!f.startsWith('tests/')) scripts.push([f, await Bun.file(join(GAME, f)).text()]);

/** Each name that one of `patterns` finds in the scripts and `known` does not have. */
function unknown(known, patterns) {
  const out = [];
  for (const [f, text] of scripts) for (const p of patterns) for (const [, name] of text.matchAll(p)) if (!known.has(name)) out.push(`${f}: ${name}`);
  return out;
}

test('each pictogram that a script names has a drawing', async () => {
  const known = new Set(Object.keys(await json('hud/art/icons.json')));
  expect(unknown(known, [/"icon": "(\w+)"/g, /"parts": \[&"(\w+)"/g, /\b(?:note|_note|feed|dead)\([^\n]*?[[ ]&"(\w+)"(?=[,\]])/g])).toEqual([]);
});
