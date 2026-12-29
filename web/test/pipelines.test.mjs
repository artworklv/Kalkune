import { expect, test } from 'bun:test';
import { install } from '../src/pipelines.js';

globalThis.requestAnimationFrame ??= () => {};
function card() {
  class GL {
    getProgramParameter(p) { return p.reads.length; }
    getActiveAttrib(p, i) { return { name: p.reads[i] }; }
    getAttribLocation(p, name) { return name; }
    getAttachedShaders() { return []; }
  }
  for (const name of ['useProgram', 'bindVertexArray', 'enableVertexAttribArray', 'disableVertexAttribArray', 'vertexAttribPointer', 'vertexAttribIPointer', 'vertexAttribDivisor', 'enable', 'disable', 'blendFunc', 'blendFuncSeparate', 'blendEquation', 'blendEquationSeparate', 'colorMask', 'activeTexture', 'bindTexture', 'texImage2D', 'texImage3D', 'texStorage2D', 'texStorage3D', 'bindRenderbuffer', 'renderbufferStorage', 'renderbufferStorageMultisample', 'bindFramebuffer', 'framebufferTexture2D', 'framebufferTextureLayer', 'framebufferRenderbuffer', 'drawArrays', 'drawElements', 'drawRangeElements', 'drawArraysInstanced', 'drawElementsInstanced']) GL.prototype[name] = () => {};
  return [install(GL.prototype), new GL()];
}
const mesh = (gl, stride) => { const a = {}; gl.bindVertexArray(a); gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 3, 5126, false, stride, 0); gl.enableVertexAttribArray(1); gl.vertexAttribPointer(1, 2, 5126, false, stride, 12); return a; };

test('a pipeline is a program with one form of what it reads, one blending and one target', () => {
  const [counter, gl] = card(), a = mesh(gl, 20), b = mesh(gl, 32), position = { reads: [0] }, all = { reads: [0, 1] };
  const count = (...draws) => { counter.start(); for (const [p, m, before] of draws) { before?.(); gl.useProgram(p); gl.bindVertexArray(m); gl.drawElements(); } return counter.stop().count; };
  expect(count([all, a], [all, a])).toBe(1);
  expect(count([all, a], [all, b])).toBe(2);
  expect(count([all, a], [position, a])).toBe(2);
  expect(count([all, a], [all, a, () => { gl.enable(0x0BE2); gl.blendFunc(1, 1); }])).toBe(2);
  // without colours the blending makes no difference
  gl.colorMask(false, false, false, false);
  expect(count([all, a], [all, a, () => gl.disable(0x0BE2)])).toBe(1);
  const [small, large] = [{}, {}];
  for (const [buffer, format] of [[small, 33189], [large, 35056]]) { const depth = {}; gl.bindRenderbuffer(1, depth); gl.renderbufferStorage(1, format); gl.bindFramebuffer(36160, buffer); gl.framebufferRenderbuffer(36160, 36096, 1, depth); }
  expect(count([all, a, () => gl.bindFramebuffer(36160, small)], [all, a, () => gl.bindFramebuffer(36160, large)])).toBe(2);
});

test('up to the limit a frame makes none new, over it all of them', () => {
  const [counter, gl] = card(), a = mesh(gl, 20), programs = Array.from({ length: 97 }, () => ({ reads: [0] }));
  const frame = (n) => { for (const p of programs.slice(0, n)) { gl.useProgram(p); gl.bindVertexArray(a); gl.drawArrays(); } };
  const made = (n) => { counter.start(); frame(n); counter.stop(); counter.start(); for (let i = 0; i < 10; i++) frame(n); return counter.stop().made; };
  expect(made(96)).toBe(0);
  expect(made(97)).toBeGreaterThan(900);
});
