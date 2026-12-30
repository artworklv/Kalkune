import { expect, test } from 'bun:test';
import { levels } from '../src/levels.js';

test('a picture has its levels down to one pixel, without the alpha', () => {
  const rgba = Uint8ClampedArray.from([0, 10, 20, 255, 100, 10, 20, 255, 0, 10, 20, 255, 100, 14, 20, 0]);
  expect([...levels(rgba, 2)]).toEqual([0, 10, 20, 100, 10, 20, 0, 10, 20, 100, 14, 20, 50, 11, 20]);
});
