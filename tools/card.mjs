// The limits of the card of a player on this computer: a script for `before` of page.mjs.
//
// A Mac and Direct3D (Chrome on Windows) give one stage of a program 16 textures, a desktop driver of OpenGL gives 32. What the engine does
// with that number is different then, and no run on such a computer shows it. A block of uniforms has 16 KB there and not 64.
export const MAC = `(() => {
  const P = WebGL2RenderingContext.prototype, asked = P.getParameter, link = P.linkProgram, all = [];
  P.getParameter = function (what) { return what === 0x8872 || what === 0x8B4C ? 16 : what === 0x8B4D ? 32 : what === 0x8A30 ? 16384 : asked.call(this, what); };
  P.linkProgram = function (p) { all.push([this, p]); return link.call(this, p); };
  const activate = P.activeTexture, bad = new Set();
  P.activeTexture = function (at) { if (at - 0x84C0 >= 32) bad.add('unit ' + (at - 0x84C0)); activate.call(this, at); };
  const read = P.getActiveUniform, state = P.getProgramParameter;
  // [name of each sampler, its unit] of the programs with more samplers than the card takes, and the most of all programs
  window.CARD = { bad, programs() {
    let most = 0;
    const over = [], SAMPLER = new Set([0x8B5E, 0x8B5F, 0x8B60, 0x8B62, 0x8DC1, 0x8DC4, 0x8DC5, 0x8DCA, 0x8DCB, 0x8DCC, 0x8DCF, 0x8DD2, 0x8DD3, 0x8DD4, 0x8DD7]);
    for (const [gl, p] of all) {
      if (gl.isProgram?.(p) === false || !state.call(gl, p, 0x8B82)) continue;
      const names = [];
      for (let i = 0, n = state.call(gl, p, 0x8B86); i < n; i++) { const u = read.call(gl, p, i); if (SAMPLER.has(u.type)) names.push(...Array(u.size).fill(u.name)); }
      most = Math.max(most, names.length);
      if (names.length > 16) over.push(names);
    }
    return { programs: all.length, most, over };
  } };
})();`;
