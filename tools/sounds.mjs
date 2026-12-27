#!/usr/bin/env bun
// Puts the sounds of the web build into packs (web/src/sounds.js), in the order in which the game asks for them (game/audio/mix.json).
//   sounds.mjs <directory of the sounds in the build>
import { readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), dir = process.argv[2], SIZE = 1.5e6;
const { takes } = JSON.parse(readFileSync(join(ROOT, 'game/audio/mix.json'), 'utf8'));
const late = new RegExp(/^const LATE := "(.+?)"/m.exec(readFileSync(join(ROOT, 'game/audio/audio.gd'), 'utf8'))[1]);
const names = [false, true].map((x) => Object.keys(takes).filter((t) => late.test(t) === x).flatMap((t) => Array.from({ length: takes[t] }, (_, i) => `${t}${takes[t] > 1 ? `_${i + 1}` : ''}.ogg`)));
const packs = [], files = {};
for (const group of names) {
  let parts = [], size = 0;
  const end = () => { if (parts.length) { writeFileSync(join(dir, `pack_${packs.length}.bin`), Buffer.concat(parts)); packs.push(`pack_${packs.length}.bin`); parts = []; size = 0; } };
  for (const name of group) {
    const bytes = readFileSync(join(dir, name));
    files[name] = [packs.length, size, bytes.length];
    parts.push(bytes);
    size += bytes.length;
    rmSync(join(dir, name));
    if (size > SIZE) end();
  }
  end();
}
writeFileSync(join(dir, 'packs.json'), JSON.stringify({ packs, files }));
console.log(`sounds: ${Object.keys(files).length} files in ${packs.length} packs`);
