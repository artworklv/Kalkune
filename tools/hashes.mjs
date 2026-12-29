#!/usr/bin/env bun
// Writes files.json into a web build: { path: [SHA-256, bytes] } of the files that the page keeps by their content (web/src/kept.js).
//   hashes.mjs <build/web>      the last step of the build: a file that changes after it is loaded again at each visit
import { join } from 'node:path';

const ROOT = process.argv[2], LEAST = 4096;      // bytes: a smaller file is quicker to load than to look up
// the browser reads these itself, without this list
const OTHER = /^(index\.html|index\.js|files\.json|\w+Worker\.js|loader\.js|index\..*\.(png|js)|front\..*|share\.png)$|\.ogg$|\.txt$/;
const out = {};
for (const path of (await Array.fromAsync(new Bun.Glob('**/*').scan({ cwd: ROOT }))).sort()) {
  const file = Bun.file(join(ROOT, path));
  if (OTHER.test(path) || file.size < LEAST) continue;
  out[path] = [new Bun.CryptoHasher('sha256').update(await file.arrayBuffer()).digest('hex'), file.size];
}
if (!out['index.wasm'] || !out['models/k16.glb']) { console.error(`hashes.mjs: ${ROOT} is no web build`); process.exit(1); }
await Bun.write(join(ROOT, 'files.json'), JSON.stringify(out));
console.log(`files.json: ${Object.keys(out).length} files, ${(Object.values(out).reduce((n, [, b]) => n + b, 0) / 1e6).toFixed(0)} MB`);
