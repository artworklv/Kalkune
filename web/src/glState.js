// The engine binds each texture of a material again for each draw call: 12 700 calls in a frame of the yard, and the browser
// checks each of them. Here only a call that changes something goes on. The engine also asks for 2 states in each frame, and
// such a question waits until the graphics process has done all calls before it: the answer is known here.
//
// The engine gives the textures of a material the units 0, 1, 2, … and its own ones the last units of MAX_TEXTURE_IMAGE_UNITS: the depth
// has the 7th from the end. It binds the depth once, before all transparent things. A Mac and Direct3D say 16, so a pane with 10
// textures put its last one over the depth, and the smoke after it read the hinges of the doors: it had straight cuts. That number is
// only how many textures ONE program may use; a unit can be any of MAX_COMBINED_TEXTURE_IMAGE_UNITS, at least 32 in each WebGL 2.
// So the engine hears 32 on each card, and what we test on one computer is the same on all.
//
// The KTX2 loader of the engine takes ASTC for a texture with alpha where the card has it (a Mac, a phone) and calls the format "HDR",
// because its texels are linear. Without the HDR extension the engine then unpacks it to half floats: 8 bytes a texel in place of 1.
// The blocks are plain LDR blocks with the same GL format, so a card with ASTC can take them: the engine hears that it has HDR too.
import { createLetters } from './letters.js';

const COMPLETE = 0x8CD5, TEXTURE = 0x84C0, SCISSOR = 0x0C11, FRAMEBUFFER = 0x8D40, DRAW = 0x8CA9, BOUND = 0x8CA6, CUBE = 0x8513, MAX_UNITS = 0x8872, ARRAY = 0x8892, ARRAY_BOUND = 0x8894, FEEDBACK = 0x8C8E;
/** The units that the engine divides. */
export const UNITS = 32;

/** Puts the filter into the WebGL functions of `P` (WebGL2RenderingContext.prototype) for the first context that uses them. */
export function install(P) {
  const gl = {}, units = [], blank = new WeakSet(), letters = createLetters(gl);
  let unit = 0, real = 0, scissor = false, target = null, home = null;
  // the page has one context for the game; another one (a small canvas of a tool) goes past this filter
  const mine = (c) => (home ??= c) === c;
  const wrap = (name, make) => { gl[name] = P[name]; if (gl[name]) P[name] = make(gl[name]); };
  const reach = (c) => { if (unit !== real) { gl.activeTexture.call(c, TEXTURE + unit); real = unit; } };

  wrap('activeTexture', (f) => function (at) { if (mine(this)) unit = at - TEXTURE; else f.call(this, at); });
  wrap('bindTexture', (f) => function (kind, texture) {
    if (!mine(this)) return f.call(this, kind, texture);
    const now = units[unit] ??= new Map();
    texture ??= null;
    if (now.get(kind) === texture) return;
    reach(this);
    f.call(this, kind, texture);
    now.set(kind, texture);
    // the engine has the shadow of a lamp and of the sun in one unit; a program for both (passes.js) reads the lamp from the next one
    if (kind === CUBE && unit === UNITS - 3) {
      unit--;
      this.bindTexture(kind, texture);
      unit++;
    }
  });
  for (const name of Object.getOwnPropertyNames(P)) {
    if (!/^(tex(Image|SubImage|Storage|Parameter)|compressedTex|copyTex|generateMipmap|getTexParameter)/.test(name)) continue;
    const whole = name === 'texImage2D', part = /^(tex(SubImage|Storage)2D|copyTex|compressedTex|generateMipmap)/.test(name);
    wrap(name, (f) => function (...a) {
      if (!mine(this)) return f.apply(this, a);
      reach(this);
      const texture = whole || part ? units[unit]?.get(a[0]) : null;
      if (whole && letters.send(this, texture, ...a)) return;
      if (part) letters.forget(texture);
      return f.apply(this, a);
    });
  }
  wrap('deleteTexture', (f) => function (texture) {
    if (mine(this)) for (const now of units) if (now) for (const [kind, t] of now) if (t === texture) now.set(kind, null);
    f.call(this, texture);
  });
  wrap('enable', (f) => function (what) { if (what === SCISSOR && mine(this)) scissor = true; f.call(this, what); });
  wrap('disable', (f) => function (what) { if (what === SCISSOR && mine(this)) scissor = false; f.call(this, what); });
  wrap('bindFramebuffer', (f) => function (at, buffer) { if ((at === FRAMEBUFFER || at === DRAW) && mine(this)) target = buffer ?? null; f.call(this, at, buffer); });
  wrap('deleteFramebuffer', (f) => function (buffer) { if (buffer === target && mine(this)) target = null; f.call(this, buffer); });
  // the engine asks for each new framebuffer, only to tell a fault, and waits until the graphics process has done all calls before it: 8 s of the loading
  wrap('checkFramebufferStatus', (f) => function (at) { return mine(this) ? COMPLETE : f.call(this, at); });
  // the engine reads the places of a new MultiMesh back that nobody has written: zeros, and the same wait
  wrap('bufferData', (f) => function (at, data, use, from, n) {      // (the browser looks at the number of the arguments)
    if (at === ARRAY && mine(this)) { const b = gl.getParameter.call(this, ARRAY_BOUND); if (b) blank[typeof data === 'number' || !data ? 'add' : 'delete'](b); }
    if (from === undefined) f.call(this, at, data, use);
    else f.call(this, at, data, use, from, n);
  });
  wrap('bufferSubData', (f) => function (at, to, data, from, n) {
    if (at === ARRAY && mine(this)) blank.delete(gl.getParameter.call(this, ARRAY_BOUND));
    if (from === undefined) f.call(this, at, to, data);
    else f.call(this, at, to, data, from, n);
  });
  wrap('copyBufferSubData', (f) => function (from, to, ...a) { blank.delete(gl.getParameter.call(this, to === ARRAY ? ARRAY_BOUND : to)); f.call(this, from, to, ...a); });
  wrap('bindBufferBase', (f) => function (at, i, b) { if (at === FEEDBACK && b) blank.delete(b); f.call(this, at, i, b); });
  wrap('getBufferSubData', (f) => function (at, from, to, start = 0, n = 0) {
    if (at === ARRAY && mine(this) && blank.has(gl.getParameter.call(this, ARRAY_BOUND))) {
      const size = to.BYTES_PER_ELEMENT ?? 1;
      new Uint8Array(to.buffer, to.byteOffset + start * size, n ? n * size : to.byteLength - start * size).fill(0);
    } else f.call(this, at, from, to, start, n);
  });
  wrap('getSupportedExtensions', (f) => function () {
    let names = f.call(this);
    if (!mine(this) || !names) return names;
    // the engine takes each extension of this list. With this one the browser of Linux ends all programs that are complete in one go: shaders.js
    names = names.filter((n) => n !== 'KHR_parallel_shader_compile');
    return names.includes('WEBGL_compressed_texture_astc') ? [...names, 'KHR_texture_compression_astc_hdr'] : names;
  });
  wrap('getParameter', (f) => function (what) {
    if (mine(this)) {
      if (what === SCISSOR) return scissor;
      if (what === BOUND) return target;
      if (what === MAX_UNITS) return UNITS;
    }
    return f.call(this, what);
  });
}
