// The ground of the world map for a run without a page (game/map/ground.gd): map/ground.js with a pen in the place of a
// canvas. Frames on stdin and stdout: [length, uint32][JSON of a question, or { file } with a long one] -> [length][answer].
// Arguments: the directory with town_relief.bin, town_meta.json and town_cover.json; a directory for the files of the answers.
// { op: 'init', houses, pond, park, trees } -> the JSON { places, spots, streets, waters, fence }; it needs no picture.
// { op: 'tile', L, i, k, n, ratio } -> the path of a file with the records of pen.js for this tile: megabytes go too slowly
// through the pipe for a frame of the game. The game removes the file. An empty answer = a fault, its text on stderr.
import { join } from 'node:path';
import { createGround } from './ground.js';
import { Sheet } from './pen.js';

const [dir, room] = process.argv.slice(2);
const ground = createGround({ canvas: (w, h) => new Sheet(w, h), load: (name) => Bun.file(join(dir, name)).arrayBuffer() });
let pictures = false, files = 0;
async function answer(question) {
  if (question.op === 'init') return new Uint8Array(await ground.names(question));
  if (!pictures) { ground.pictures(); pictures = true; }
  const path = join(room, `${++files}.bin`);
  await Bun.write(path, ground.tile(question).bytes());
  return new TextEncoder().encode(path);
}

let have = Buffer.alloc(0);
for await (const chunk of Bun.stdin.stream()) {
  have = Buffer.concat([have, chunk]);
  while (have.length >= 4 && have.length >= 4 + have.readUInt32LE(0)) {
    const n = have.readUInt32LE(0), head = Buffer.alloc(4);
    let question = JSON.parse(have.subarray(4, 4 + n).toString());
    if (question.file) { const f = Bun.file(question.file); question = await f.json(); await f.delete(); }
    let out = new Uint8Array(0);
    try { out = await answer(question); } catch (e) { console.error(`map: ${e?.stack ?? e}`); }
    have = have.subarray(4 + n);
    head.writeUInt32LE(out.length);
    process.stdout.write(head);
    process.stdout.write(out);
  }
}
