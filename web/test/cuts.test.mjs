import { expect, test } from 'bun:test';
import { cuts } from '../../tools/cuts.mjs';

const W = 300, H = 200;
const picture = (f) => { const rgb = new Uint8Array(W * H * 3); for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) rgb.fill(f(x, y), 3 * (y * W + x), 3 * (y * W + x) + 3); return { w: W, h: H, rgb }; };
const wall = (x) => (x < 90 ? 60 : 120), soft = (x, y) => 60 * Math.exp(-((x - 170) ** 2 + (y - 100) ** 2) / 3000);

test('a soft cloud has no cut, also over the edge of a wall', () => {
  expect(cuts(picture(wall), picture((x, y) => wall(x) + soft(x, y)))).toEqual([]);
});

test('a corner without smoke and a thin line through the cloud are found', () => {
  const cloud = (x, y) => wall(x) + ((x < 150 && y < 80) || (x === 200 && y > 80) ? 0 : 40);
  const found = cuts(picture(wall), picture(cloud));
  expect(found.some((c) => c.along === 'row' && Math.abs(c.at - 80) < 4)).toBe(true);
  expect(found.some((c) => c.along === 'column' && Math.abs(c.at - 150) < 4)).toBe(true);
  expect(found.some((c) => c.along === 'column' && Math.abs(c.at - 200) < 4)).toBe(true);
});
