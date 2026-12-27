import { expect, test } from 'bun:test';
import { install } from '../src/glState.js';

function card() {
  const calls = [];
  class GL {}
  for (const name of ['activeTexture', 'bindTexture', 'texImage2D', 'deleteTexture', 'enable', 'disable', 'bindFramebuffer', 'deleteFramebuffer', 'getParameter']) {
    GL.prototype[name] = function (...a) { calls.push([name, ...a]); return 'asked'; };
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

test('another context goes past the filter', () => {
  const { gl, GL, calls } = card(), other = new GL(), a = {};
  gl.bindTexture(1, a);
  other.bindTexture(1, a);
  other.bindTexture(1, a);
  expect(calls.length).toBe(3);
});
