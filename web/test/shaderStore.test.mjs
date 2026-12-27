import { afterEach, expect, test } from 'bun:test';
import { pack, recall } from '../src/shaderStore.js';

const real = globalThis.fetch;
afterEach(() => { globalThis.fetch = real; });

test('the page gets the texts back exactly, and the file is small', async () => {
  const body = Array.from({ length: 4000 }, (_, i) => (i % 7 ? `  x${i} = ${Math.sin(i)};` : '}')).join('\n');
  const programs = Array.from({ length: 40 }, (_, i) => [`#version 300 es\n#define V${i % 5}\n${body}`, `#version 300 es\n#define A${i}\n\n${body}\n\n  end${i}();\n${body}\n`]);
  const file = await pack(programs);
  expect(file.byteLength).toBeLessThan(200000);
  globalThis.document = { baseURI: 'http://localhost/' };
  globalThis.fetch = async () => new Response(file);
  expect(await recall()).toEqual(programs);
});

test('without the file the page has no programs in advance', async () => {
  globalThis.document = { baseURI: 'http://localhost/' };
  globalThis.fetch = async () => new Response('no', { status: 404 });
  expect(await recall()).toEqual([]);
});
