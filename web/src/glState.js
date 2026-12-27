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
const TEXTURE = 0x84C0, SCISSOR = 0x0C11, FRAMEBUFFER = 0x8D40, DRAW = 0x8CA9, BOUND = 0x8CA6, CUBE = 0x8513, MAX_UNITS = 0x8872;
/** The units that the engine divides. */
export const UNITS = 32;

/** Puts the filter into the WebGL functions of `P` (WebGL2RenderingContext.prototype) for the first context that uses them. */
export function install(P) {
  const gl = {}, units = [];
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
    wrap(name, (f) => function (...a) { if (mine(this)) reach(this); return f.apply(this, a); });
  }
  wrap('deleteTexture', (f) => function (texture) {
    if (mine(this)) for (const now of units) if (now) for (const [kind, t] of now) if (t === texture) now.set(kind, null);
    f.call(this, texture);
  });
  wrap('enable', (f) => function (what) { if (what === SCISSOR && mine(this)) scissor = true; f.call(this, what); });
  wrap('disable', (f) => function (what) { if (what === SCISSOR && mine(this)) scissor = false; f.call(this, what); });
  wrap('bindFramebuffer', (f) => function (at, buffer) { if ((at === FRAMEBUFFER || at === DRAW) && mine(this)) target = buffer ?? null; f.call(this, at, buffer); });
  wrap('deleteFramebuffer', (f) => function (buffer) { if (buffer === target && mine(this)) target = null; f.call(this, buffer); });
  wrap('getSupportedExtensions', (f) => function () {
    const names = f.call(this);
    return mine(this) && names?.includes('WEBGL_compressed_texture_astc') ? [...names, 'KHR_texture_compression_astc_hdr'] : names;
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
