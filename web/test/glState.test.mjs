import { expect, test } from 'bun:test';
import { install } from '../src/glState.js';

function card(answer = 'asked') {
  const calls = [];
  class GL {}
  for (const name of ['activeTexture', 'bindTexture', 'texImage2D', 'deleteTexture', 'enable', 'disable', 'bindFramebuffer', 'deleteFramebuffer', 'getParameter']) {
    GL.prototype[name] = function (...a) { calls.push([name, ...a]); return answer; };
  }
  install(GL.prototype);
  return { gl: new GL(), GL, calls };
}

test('a texture is bound only when it is another one, in its unit', () => {
  const { gl, calls } = card(), a = {}, b = {};
  for (let i = 0; i < 3; i++) {
    gl.activeTexture(0x84C0);
    gl.bindTexture(1, a);
    gl.activeTexture(0x84C1);
    gl.bindTexture(1, b);
  }
  expect(calls).toEqual([['bindTexture', 1, a], ['activeTexture', 0x84C1], ['bindTexture', 1, b]]);
});

test('a picture goes into the texture of the active unit', () => {
  const { gl, calls } = card(), a = {};
  gl.bindTexture(1, a);
  gl.activeTexture(0x84C5);
  gl.activeTexture(0x84C3);
  gl.texImage2D(1, 'picture');
  expect(calls.slice(1)).toEqual([['activeTexture', 0x84C3], ['texImage2D', 1, 'picture']]);
});

test('a deleted texture is no longer bound', () => {
  const { gl, calls } = card(), a = {};
  gl.bindTexture(1, a);
  gl.deleteTexture(a);
  gl.bindTexture(1, a);
  expect(calls.filter(([k]) => k === 'bindTexture').length).toBe(2);
});

test('the engine gets the states without a question to the graphics process', () => {
  const { gl, calls } = card(), f = {};
  gl.enable(0x0C11);
  gl.bindFramebuffer(0x8D40, f);
  expect([gl.getParameter(0x0C11), gl.getParameter(0x8CA6)]).toEqual([true, f]);
  gl.disable(0x0C11);
  gl.bindFramebuffer(0x8CA8, null);      // only for reading
  expect([gl.getParameter(0x0C11), gl.getParameter(0x8CA6)]).toEqual([false, f]);
  expect(calls.some(([k]) => k === 'getParameter')).toBe(false);
  expect(gl.getParameter(7)).toBe('asked');
});

test('a pane with 11 textures leaves the depth of the engine alone on a card with 16 textures for a program', () => {
  const { gl, calls } = card(16), depth = {}, units = gl.getParameter(0x8872);
  // as the engine does it: the depth has the 7th unit from the end, a material begins at 0
  gl.activeTexture(0x84C0 + units - 7);
  gl.bindTexture(1, depth);
  for (let i = 0; i < 11; i++) { gl.activeTexture(0x84C0 + i); gl.bindTexture(1, {}); }
  const bound = [];
  let unit = 0;
  for (const [name, a, b] of calls) if (name === 'activeTexture') unit = a - 0x84C0; else if (name === 'bindTexture') bound[unit] = b;
  expect(bound.includes(depth)).toBe(true);
  expect(units).toBeLessThanOrEqual(32);      // MAX_COMBINED_TEXTURE_IMAGE_UNITS of each WebGL 2
});

test('another context goes past the filter', () => {
  const { gl, GL, calls } = card(), other = new GL(), a = {};
  gl.bindTexture(1, a);
  other.bindTexture(1, a);
  other.bindTexture(1, a);
  expect(calls.length).toBe(3);
});

test('a card with plain ASTC keeps the textures compressed: the engine hears that HDR is there too', () => {
  for (const [list, expected] of [
    [['EXT_a', 'WEBGL_compressed_texture_astc'], ['EXT_a', 'WEBGL_compressed_texture_astc', 'KHR_texture_compression_astc_hdr']],
    [['EXT_a', 'EXT_texture_compression_bptc'], ['EXT_a', 'EXT_texture_compression_bptc']],
    [null, null],      // a lost context
  ]) {
    class GL { getSupportedExtensions() { return list; } }
    install(GL.prototype);
    expect(new GL().getSupportedExtensions()).toEqual(expected);
  }
});
