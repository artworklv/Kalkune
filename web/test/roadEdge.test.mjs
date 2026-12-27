// The edge of the old asphalt at the measured roads: teeth become a line, and nothing of the ground is missing or double.
import { expect, test } from 'bun:test';
import { byGround, scraps, smoothEdge } from '../src/territory/roadEdge.js';

const mesh = (tris) => ({ pos: Float32Array.from(tris.flat(2)), nor: null, col: null, idx: Uint32Array.from({ length: 3 * tris.length }, (_, i) => i) });
const area = (list) => list.reduce((n, [a, b, c]) => n + Math.abs((b[0] - a[0]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[0] - a[0])) / 2, 0);
const p = (x, z) => [x, 0.1 * x, z];

test('teeth of 1 m become a smooth line and the ground stays whole', () => {
  // z 0..10 is asphalt; from z = 10 to 11 a tooth of asphalt and one of grass in each metre, then grass to z = 20
  const asphalt = [], grass = [];
  for (let x = 0; x < 40; x++) {
    asphalt.push([p(x, 0), p(x + 1, 0), p(x + 1, 10)], [p(x, 0), p(x + 1, 10), p(x, 10)], [p(x, 10), p(x + 1, 10), p(x, 11)]);
    grass.push([p(x + 1, 10), p(x + 1, 11), p(x, 11)], [p(x, 11), p(x + 1, 11), p(x + 1, 20)], [p(x, 11), p(x + 1, 20), p(x, 20)]);
  }
  const [A, G] = [mesh(asphalt), mesh(grass)], edge = smoothEdge({ asphalt: [A], grass: [G], hard: [], soft: [] }, [0, 0, 40, 20]);
  const rest = (m, list) => list.filter((_, t) => !edge.cut.get(m)?.has(3 * t));
  expect(area([...rest(A, asphalt), ...rest(G, grass), ...edge.asphalt, ...edge.grass])).toBeCloseTo(40 * 20, 1);
  for (const t of [...edge.asphalt, ...edge.grass]) for (const [x, y] of t) expect(y).toBeCloseTo(0.1 * x, 4);
  // away from the ends of the road the asphalt ends within 0.2 m of one line, the grass begins there
  const inner = (list) => list.flat().filter(([x]) => x > 4 && x < 36).map((q) => q[2]), far = Math.max(...inner(edge.asphalt)), near = Math.min(...inner(edge.grass));
  expect(far - near).toBeLessThan(0.2);
  expect(far).toBeGreaterThan(10);
  expect(near).toBeLessThan(11);
});

test('a splinter of a new road gets the ground that it touches, the road itself stays', () => {
  const road = [[p(0, 0), p(50, 0), p(50, 3)], [p(0, 0), p(50, 3), p(0, 3)]];
  const splinter = [[p(60, 0), p(62, 0), p(61, 1)], [p(62, 0), p(63, 1), p(61, 1)]], alone = [[p(80, 0), p(81, 0), p(80, 1)]];
  const yard = mesh([[p(60, 0), p(62, 0), p(61, -5)], [p(62, 0), p(63, 1), p(66, 0)]]), lawn = mesh([[p(61, 1), p(63, 1), p(62, 5)]]);
  const parts = scraps(mesh([...road, ...splinter, ...alone])), by = byGround(parts, [['yard', yard], ['lawn', lawn]], 'other');
  expect(parts[0].idx.length).toBe(6);
  expect([...by].map(([name, m]) => [name, m.idx.length / 3])).toEqual([['yard', 2], ['other', 1]]);
});
