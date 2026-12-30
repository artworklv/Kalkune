import { expect, test } from 'bun:test';
import { shareOcclusion } from '../src/post.js';

// the block of the engine twice, as in its real text: the finer levels first
const block = (head) => `${head}
	float occlusion = 0.0f;
	for (int j = sample_width; --j >= 0;) {
		vec2 duv = (float(o) - sample_mid) * rcos + base_duv;
		for (int i = sample_width - o - o; --i >= 0;) {
			duv += rcos; // March
		}
	}
	occlusion *= ssao_intensity * average_samples;
`;
const text = (level, last = block('const int notch_01 = 1;')) => `#version 300 es\n#define ${level}\n${block('// rings')}${last}`;

test('only the level that the game uses reads half of the places, and only in its own block', () => {
  const out = shareOcclusion(text('USE_SSAO_MED'));
  expect(out).toStartWith(`#version 300 es\n#define USE_SSAO_MED\n${block('// rings')}`);
  expect(out).toContain('duv += 2.0 * rcos;');
  expect(out.split('if (depth > 0.0 && depth < 1.0) for (int j').length).toBe(2);
  expect(out).toContain('occlusion *= 2.0 * ssao_intensity * average_samples;');
  expect(shareOcclusion(text('USE_SSAO_HIGH'))).toBe(text('USE_SSAO_HIGH'));
});

test('a text of another engine stays as it is', () => {
  const other = text('USE_SSAO_MED', block('const int notch_01 = 1;').replace('duv += rcos;', 'duv = next(duv);'));
  expect(shareOcclusion(other)).toBe(other);
});
