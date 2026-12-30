// A process for the tests of game/core/helper.gd: the frames of web/src/ways/native.js. { say } comes back after { wait } ms,
// { end: true } ends the process without an answer.
let have = Buffer.alloc(0);
for await (const chunk of Bun.stdin.stream()) {
  have = Buffer.concat([have, chunk]);
  while (have.length >= 4 && have.length >= 4 + have.readUInt32LE(0)) {
    const n = have.readUInt32LE(0), question = JSON.parse(have.subarray(4, 4 + n).toString());
    have = have.subarray(4 + n);
    if (question.end) process.exit(3);
    if (question.wait) await Bun.sleep(question.wait);
    const out = Buffer.from(JSON.stringify({ say: question.say, pid: process.pid })), head = Buffer.alloc(4);
    head.writeUInt32LE(out.length);
    process.stdout.write(Buffer.concat([head, out]));
  }
}
