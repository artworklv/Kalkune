// Counts the render pipelines of the frames (?pipelines). A graphics card has one for each program with one form of the vertices, one
// blending and one kind of target. Chrome on a Mac (ANGLE with Metal, mtl_pipeline_cache.mm) keeps the ones used last: when it has `FULL`
// of them, it goes back to `KEPT`. A frame uses them in the same order as the frame before. So a frame with more than `FULL` finds none
// of them and makes all again, 0.1 ms each: 10 ms at the places with the most things. Below the limit it makes none.
const FULL = 96, KEPT = 64;
/** So many are allowed in a view (tools/pipelines.mjs): less than `FULL`, because a fight adds some (13 at house 16). */
export const LIMIT = 90;
const BLEND = 0x0BE2, READ = 0x8CA8, ATTRIBUTES = 0x8B89, FACE = 0x8515, LAST_FACE = 0x851A, CUBE = 0x8513, ACTIVE = 0x84C0;

/** Puts the counter into the WebGL functions of `P`, below those of the other files: it sees what the browser gets. */
export function install(P) {
  const arrays = new WeakMap(), none = { list: [], forms: new Map() }, buffers = new WeakMap(), formats = new WeakMap(), numbers = new WeakMap(), places = new WeakMap(), units = new Map();
  let on = false, seen = new Map(), kept = new Set(), made = 0, frames = 0, last = '', next = 0;
  let program = null, array = none, target = null, box = null, unit = ACTIVE, blend = false, how = '', sum = '', mask = 'true,true,true,true';
  const after = (name, note) => { const f = P[name]; P[name] = function (...a) { const out = f.apply(this, a); note.call(this, ...a); return out; }; };
  const number = (o) => numbers.get(o) ?? (numbers.set(o, ++next), next);

  after('useProgram', (p) => { program = p; });
  after('bindVertexArray', (a) => { array = a ? arrays.get(a) ?? (arrays.set(a, { list: [], forms: new Map() }), arrays.get(a)) : none; });
  const set = (i, key, value) => { const x = array.list[i] ??= { on: false, form: '', step: 0 }; if (x[key] !== value) { x[key] = value; array.forms.clear(); } };
  after('enableVertexAttribArray', (i) => set(i, 'on', true));
  after('disableVertexAttribArray', (i) => set(i, 'on', false));
  after('vertexAttribPointer', (i, size, type, normal, stride) => set(i, 'form', `${size} ${type} ${!!normal} ${stride}`));
  after('vertexAttribIPointer', (i, size, type, stride) => set(i, 'form', `${size} ${type} int ${stride}`));
  after('vertexAttribDivisor', (i, step) => set(i, 'step', step));
  after('enable', (what) => { if (what === BLEND) blend = true; });
  after('disable', (what) => { if (what === BLEND) blend = false; });
  for (const name of ['blendFunc', 'blendFuncSeparate']) after(name, (...a) => { how = a.join(); });
  for (const name of ['blendEquation', 'blendEquationSeparate']) after(name, (...a) => { sum = a.join(); });
  after('colorMask', (...a) => { mask = a.join(); });

  // the formats of the targets
  after('activeTexture', (at) => { unit = at; });
  after('bindTexture', (kind, t) => { units.set(`${unit} ${kind}`, t); });
  const format = (kind, f) => { const t = units.get(`${unit} ${kind >= FACE && kind <= LAST_FACE ? CUBE : kind}`); if (t) formats.set(t, f); };
  for (const name of ['texImage2D', 'texImage3D']) after(name, (kind, level, f) => { if (!level) format(kind, f); });
  for (const name of ['texStorage2D', 'texStorage3D']) after(name, (kind, levels, f) => format(kind, f));
  after('bindRenderbuffer', (kind, b) => { box = b; });
  after('renderbufferStorage', (kind, f) => { if (box) formats.set(box, f); });
  after('renderbufferStorageMultisample', (kind, samples, f) => { if (box) formats.set(box, `${f} x${samples}`); });
  after('bindFramebuffer', (at, b) => { if (at !== READ) target = b; });
  const attach = (at, place, what) => { if (at === READ || !target) return; if (!buffers.has(target)) buffers.set(target, new Map()); buffers.get(target).set(place, what); };
  after('framebufferTexture2D', (at, place, kind, t) => attach(at, place, t));
  after('framebufferTextureLayer', (at, place, t) => attach(at, place, t));
  after('framebufferRenderbuffer', (at, place, kind, b) => attach(at, place, b));

  // the vertices as the program sees them: what it does not read makes no difference
  function form(c) {
    let out = array.forms.get(program);
    if (out !== undefined) return out;
    let list = places.get(program);
    if (!list) {
      list = Array.from({ length: c.getProgramParameter(program, ATTRIBUTES) }, (_, i) => c.getAttribLocation(program, c.getActiveAttrib(program, i).name)).filter((i) => i >= 0).sort((a, b) => a - b);
      places.set(program, list);
    }
    out = list.map((i) => { const x = array.list[i]; return x?.on ? `${i}: ${x.form} /${x.step}` : `${i}: -`; }).join(', ');
    array.forms.set(program, out);
    return out;
  }
  function count() {
    if (!on || !program) return;
    const vertices = form(this), colors = mask.includes('true');
    const targets = target ? [...buffers.get(target) ?? []].filter(([, what]) => what).map(([place, what]) => `${place} ${formats.get(what)}`).sort().join() : 'screen';
    const mode = colors ? `${mask} ${blend ? `${how} ${sum}` : 'no blending'}` : 'no colours', key = `${number(program)} | ${vertices} | ${targets} | ${mode}`;
    const known = seen.get(key);
    if (known) known.draws++; else seen.set(key, { program: number(program), vertices, targets, mode, draws: 1, source: sourceOf(this) });
    if (key === last) return;
    last = key;
    if (!kept.delete(key)) {
      made++;
      if (kept.size >= FULL) for (const old of [...kept].slice(0, kept.size - KEPT)) kept.delete(old);
    }
    kept.add(key);
  }
  // some uniforms say which material it is
  const names = new WeakMap();
  function sourceOf(c) {
    if (!names.has(program)) {
      const shaders = c.getAttachedShaders(program) ?? [], text = shaders.map((s) => c.getShaderSource(s)).join('\n');
      names.set(program, [...new Set([...(text.match(/#define (?:LAYER_\w+|\w*SCISSOR_USED|MODE_UNSHADED|OVERRIDE_POSITION|RENDER_SHADOWS)\b/g) ?? []).map((x) => x.slice(8)), ...(text.match(/uniform \w+ sampler\w+ m_\w+/g) ?? []).map((x) => x.split(' ').pop().slice(2))])].join(' '));
    }
    return names.get(program);
  }
  for (const name of ['drawArrays', 'drawElements', 'drawRangeElements', 'drawArraysInstanced', 'drawElementsInstanced']) after(name, count);

  const tick = () => { if (on) { frames++; requestAnimationFrame(tick); } };
  return {
    /** From now on the frames count, with the list of the frames before. */
    start() { seen = new Map(); made = frames = 0; on = true; requestAnimationFrame(tick); },
    /** { count: the pipelines since `start`, made: how many of them a Mac would make again in a frame, list } */
    stop() { on = false; return { count: seen.size, made: made / Math.max(1, frames), list: [...seen.values()].sort((a, b) => a.draws - b.draws) }; },
  };
}
