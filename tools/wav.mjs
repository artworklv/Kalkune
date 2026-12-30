// A WAV file: written from samples with 16 bits, and read back with 16 bits or with 32 bits and a point (the app writes those).

/** `sides` = one or two Float32Array. */
export function wav(rate, sides) {
  const n = sides[0].length, k = sides.length, out = Buffer.alloc(44 + 2 * n * k);
  out.write('RIFF', 0); out.writeUInt32LE(36 + 2 * n * k, 4); out.write('WAVEfmt ', 8); out.writeUInt32LE(16, 16); out.writeUInt16LE(1, 20); out.writeUInt16LE(k, 22);
  out.writeUInt32LE(rate, 24); out.writeUInt32LE(rate * 2 * k, 28); out.writeUInt16LE(2 * k, 32); out.writeUInt16LE(16, 34); out.write('data', 36); out.writeUInt32LE(2 * n * k, 40);
  for (let i = 0; i < n; i++) sides.forEach((s, c) => out.writeInt16LE(Math.round(Math.max(-1, Math.min(1, s[i])) * 32767), 44 + 2 * (i * k + c)));
  return out;
}

/** [rate, sides] of the bytes of a file; one side is given two times. */
export function readWav(bytes) {
  const b = Buffer.from(bytes);
  if (b.toString('latin1', 0, 4) !== 'RIFF' || b.toString('latin1', 8, 12) !== 'WAVE') throw new Error('not a WAV file');
  let rate = 0, k = 0, bits = 0, kind = 0;
  for (let at = 12; at + 8 <= b.length;) {
    const name = b.toString('latin1', at, at + 4), size = b.readUInt32LE(at + 4);
    if (name === 'fmt ') { kind = b.readUInt16LE(at + 8); k = b.readUInt16LE(at + 10); rate = b.readUInt32LE(at + 12); bits = b.readUInt16LE(at + 22); }
    if (name === 'data') {
      const whole = kind === 1 && bits === 16;
      if (!(whole || (kind === 3 && bits === 32)) || k < 1) throw new Error(`a WAV file of the kind ${kind} with ${bits} bits and ${k} sides`);
      const wide = bits / 8, n = Math.floor(Math.min(size, b.length - at - 8) / wide / k), sides = [0, 1].map(() => new Float32Array(n));
      for (let i = 0; i < n; i++) for (let c = 0; c < 2; c++) { const where = at + 8 + wide * (i * k + Math.min(c, k - 1)); sides[c][i] = whole ? b.readInt16LE(where) / 32768 : b.readFloatLE(where); }
      return [rate, sides];
    }
    at += 8 + size + (size & 1);
  }
  throw new Error('a WAV file without samples');
}
