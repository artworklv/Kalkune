// The reverb of the 2 places must be a diffuse tail: the combs of the engine rang like a metal room.
import { expect, test } from 'bun:test';
import { PLACES, impulse } from '../src/audio.js';
import { bandDecay, lines } from '../../tools/echo.mjs';

const RATE = 48000;
const ctx = { sampleRate: RATE, createBuffer: (n, size) => { const all = Array.from({ length: n }, () => new Float32Array(size)); return { getChannelData: (i) => all[i] }; } };

for (const [name, late] of [['room', 0.05], ['yard', 0.45]]) {
  const rt60 = PLACES[name][1], buffer = impulse(ctx, ...PLACES[name]);
  test(`${name}: falls 60 dB in ${rt60} s, without a tone in the tail`, () => {
    for (const side of [0, 1]) {
      const tail = buffer.getChannelData(side).subarray(late * RATE);
      expect(Math.abs(bandDecay(tail, RATE, 500) / rt60 - 1)).toBeLessThan(0.15);
      expect(lines(tail.subarray(0, 0.4 * RATE), RATE)).toBeLessThan(10);
    }
  });
}

test('the measure finds the lines of a comb', () => {
  const tail = new Float32Array(0.4 * RATE);
  for (let i = 0; i < tail.length; i += 1116) tail[i] = 10 ** (-3 * i / RATE / 1.7);
  expect(lines(tail, RATE)).toBeGreaterThan(20);
});
