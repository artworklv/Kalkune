// The ways for headless Godot and the editor: the worker of the page as a process. Frames on stdin and stdout:
// [length, uint32][JSON of a question, or { file } with a long one] -> [length][answer].
import { createWays } from './index.js';

const ways = createWays();
let have = Buffer.alloc(0);
for await (const chunk of Bun.stdin.stream()) {
  have = Buffer.concat([have, chunk]);
  while (have.length >= 4 && have.length >= 4 + have.readUInt32LE(0)) {
    const n = have.readUInt32LE(0), head = Buffer.alloc(4);
    let question = JSON.parse(have.subarray(4, 4 + n).toString());
    if (question.file) { const f = Bun.file(question.file); question = await f.json(); await f.delete(); }
    const out = new Uint8Array(ways.ask(question.op === 'ways' ? { ...question, ms: 40 } : question));
    have = have.subarray(4 + n);
    head.writeUInt32LE(out.length);
    process.stdout.write(head);
    process.stdout.write(out);
  }
}
