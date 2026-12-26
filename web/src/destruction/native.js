// The destruction for headless Godot and the editor: the worker of the page as a process. Frames on stdin and stdout:
// [length, uint32][JSON of `ask`, or { file } with a long one] -> [length][Pack]. Argument: `build` of the checkout (tools/models.mjs native).
import { createDestruction } from './index.js';

const dir = process.argv[2];
const file = await Bun.file(`${dir}/site/models`).arrayBuffer(), size = new DataView(file).getUint32(0, true), base = (4 + size + 3) & ~3;
const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(file, 4, size)));
const bodies = doc.collision.map((c) => ({ ...c, faces: new Float32Array(file, base + c.faces[0], c.faces[1] / 4) }));
const world = createDestruction(await Bun.file(`${dir}/raw/k16_meta.json`).json(), await Bun.file(`${dir}/raw/kvartal.json`).json(), bodies);

let have = Buffer.alloc(0);
for await (const chunk of Bun.stdin.stream()) {
  have = Buffer.concat([have, chunk]);
  while (have.length >= 4 && have.length >= 4 + have.readUInt32LE(0)) {
    const n = have.readUInt32LE(0), head = Buffer.alloc(4);
    let question = JSON.parse(have.subarray(4, 4 + n).toString());
    if (question.file) { const f = Bun.file(question.file); question = await f.json(); await f.delete(); }
    const out = new Uint8Array(world.ask(question));
    have = have.subarray(4 + n);
    head.writeUInt32LE(out.length);
    process.stdout.write(head);
    process.stdout.write(out);
  }
}
