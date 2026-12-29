import { expect, test } from 'bun:test';
import { camera, doubled } from '../../tools/doubled.mjs';

/** A wall of `size` m that faces the camera at the distance z. */
const wall = (z, size, name) => {
  const s = size / 2, pos = Float32Array.of(-s, -s, -z, s, -s, -z, s, s, -z, -s, s, -z);
  return { pos, idx: [0, 1, 2, 0, 2, 3], box: [-s, -s, -z, s, s, -z], skip: null, name: () => name };
};
const cam = camera({ x: 0, y: 0, z: 0, yaw: 0 });

test('two walls in one plane are found with their names', () => {
  const r = doubled(cam, [wall(5, 4, 'a'), wall(5, 1, 'b')]);
  expect(r.bad).toBeGreaterThan(1000);
  expect(r.worst[0][2].sort()).toEqual(['a', 'b']);
  expect(r.worst[0][0][2]).toBeCloseTo(-5, 2);
});

test('a wall 5 mm behind another is no fault, nor is one behind the camera', () => {
  expect(doubled(cam, [wall(5, 4, 'a'), wall(5.005, 4, 'b')]).bad).toBe(0);
  expect(doubled(cam, [wall(-5, 4, 'a'), wall(-5, 4, 'b')]).bad).toBe(0);
});

test('two walls that only meet at a line are no fault', () => {
  const side = { ...wall(5, 4, 'b'), pos: Float32Array.of(0, -2, -5, 0, -2, -1, 0, 2, -1, 0, 2, -5), box: [0, -2, -5, 0, 2, -1] };
  expect(doubled(camera({ x: 1, y: 0, z: 0, yaw: 0.2 }), [wall(5, 4, 'a'), side]).bad).toBe(0);
});

test('a floor that goes on under the camera is seen to its near end', () => {
  const floor = (name) => ({ pos: Float32Array.of(-9, -1.6, 9, 9, -1.6, 9, 9, -1.6, -30, -9, -1.6, -30), idx: [0, 1, 2, 0, 2, 3], box: [-9, -1.6, -30, 9, -1.6, 9], skip: null, name: () => name });
  expect(doubled(camera({ x: 0, y: 0, z: 0, yaw: 0, pitch: -0.5 }), [floor('a'), floor('b')]).bad).toBeGreaterThan(300000);
});
