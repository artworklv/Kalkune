// The programs of the graphics card compile beside the game, not in it.
//
// The engine compiles a program where it draws it for the first time and waits for the driver: 0.4 s for a material of the
// world. The first picture has some hundred of them, and the engine also makes 4 variants of each shader that nobody draws.
// This file stands between the engine and WebGL. A new program is only noted: the engine gets the answers "compiled" and
// "linked", and the names of the uniforms come from the text. The first draw call asks for the program, the driver compiles
// some of them side by side, and until one is ready its draw calls are left out. The loading page waits for `waiting()`; later a
// new effect comes some frames late instead of a stop.
//
// On Linux (OpenGL, measured with NVIDIA) the end of a program is work of the graphics process itself (0.1 s, up to 0.3 s), and all calls
// of the page and of the browser wait for it. So we ask for the end of one program at a time: validateProgram(), the only such call that
// waits for no answer (useProgram() asks for LINK_STATUS), and a fence after it. There nobody may take KHR_parallel_shader_compile
// (glState.js hides it from the engine): with it the browser ends all programs that are complete in one go, and the tab stood for 0.5 to 2 s.
// With Metal and Direct3D the compiler is another process or thread, and the end is short: there the extension says which program is complete.
//
// Programs that do not draw the world (canvas, sky, copies, blend shapes) must be ready at their first use, because one lost
// call can stay visible. The build knows their texts too (programs.bin), so most of them are ready before it.
//
// The engine draws the depth of all things first, and the colours only where the depth is the same. With a colour program that is not ready
// this made flat black shapes (the lawn, the hands, at dusk the whole world). So a thing gets its depth in the first pass only when its
// colours were drawn in the last frame, and else with its colours. When it is too late for that, because its depth is there already, the frame does not
// go to the screen: the last picture stays, and the next frames draw no depth first.
//
// Several programs of the engine can share one of the driver (passes.js). Each keeps its own values of the uniforms.
import { UNITS } from './glState.js';
import { createCardTime } from './cardTime.js';
import { createOcclusion } from './occlusion.js';
import { bodyOf, join, passOf, plainDepth, steady } from './passes.js';
import { isLast, shareOcclusion } from './post.js';
import { fit } from './shaderStore.js';

const COMPLETED = 0x91B1, NOTED = 0, ASKED = 1, RUNNING = 2, READY = 3;
const WORLD = 'SceneDataBlock', ABSENT = 0xFFFFFFFF;
// the text of a program for the depth only, without its light (ONLY_DEPTH in game/world/depth.gdshaderinc)
const LIGHTLESS = /^#define MODE_RENDER_DEPTH\b/m, SWITCH = 'm_ONLY_DEPTH=false';
const rendererOf = (c) => c.getParameter(c.getExtension('WEBGL_debug_renderer_info')?.UNMASKED_RENDERER_WEBGL ?? 0x1F01);
const UNSHADED = /^#define MODE_UNSHADED *$/m, OWN_DEPTH = /\bm_OWN_DEPTH\b/;      // OWN_DEPTH: a shader that says so itself (town.gdshaderinc)
const TELLS = /Metal|Direct3D/;
// The last step of a program is work of the graphics process: ms for a heavy and a light one, and the least and the most that it gets in one go
const STEP = { heavy: 100, light: 33, least: 100, most: 400 };
const BUDGET = { loading: 100, game: 20 }, SOME = 8, NONE = {};      // ms for the first draw calls of a frame; so many new meshes in one question (one on a Mac)
const LIGHT = /^#define MODE_(RENDER_DEPTH|UNSHADED)\b/m;      // a program that the driver ends in a third of the time
const UNIFORM = /\buniform\s+(?:(?:lowp|mediump|highp)\s+)?(\w+)\s+(\w+)\s*(?:\[\s*(\w+)\s*\])?\s*;/g, BLOCK = /\buniform\s+(\w+)\s*\{/g;

/** The uniforms of a program from its text: more than the driver finds, because the text also has the parts that an #ifdef removes. */
export function uniformsOf(...texts) {
  const list = new Map(), blocks = [];
  for (const text of texts) {
    for (const [, type, name, size] of text.matchAll(UNIFORM)) {
      let n = 1;
      if (size) n = +size || +(new RegExp(`#define\\s+${size}\\s+(\\d+)`).exec(text)?.[1] ?? 32);
      const was = list.get(name);
      if (!was || was.size < n) list.set(name, { name: size ? `${name}[0]` : name, size: n, type });
    }
    for (const [, name] of text.matchAll(BLOCK)) if (!blocks.includes(name)) blocks.push(name);
  }
  return { list: [...list.values()], blocks };
}

// 53 bits and the length: the texts themselves are 40 MB
function hash(text) {
  let a = 0xdeadbeef, b = 0x41c6ce57;
  for (let i = 0; i < text.length; i += 2) {
    a = Math.imul(a ^ text.charCodeAt(i), 2654435761);
    b = Math.imul(b ^ a ^ text.charCodeAt(i + 1), 1597334677);
  }
  return `${text.length}.${((b ^ (b >>> 16)) >>> 11) * 4294967296 + ((a ^ (a >>> 13)) >>> 0)}`;
}

/** A program of the driver. `owners` = the programs of the engine that use it. `feedback` = [names, mode] of what it writes into a buffer (blend shapes, skeletons, particles). */
class Work {
  constructor(vertex, fragment, feedback) {
    this.vertex = vertex; this.fragment = fragment; this.feedback = feedback; this.wait = !feedback && (vertex.includes(WORLD) || fragment.includes(WORLD));
    this.heavy = this.wait && !LIGHT.test(fragment.slice(0, 3000));
    this.step = NOTED; this.program = null; this.parts = null; this.owners = new Set();
    this.fixed = new Map();      // values that are the same for all owners: the units of the textures
    this.binds = new Map();      // name of a block -> its place
    this.last = null;            // the state whose values it has
    this.now = new Map();        // name -> the value that the driver has
    this.dueAt = 0;
    this.rare = false;           // no scene of the game that we know draws it: the loading does not wait for it
    this.met = new Map();        // the meshes that it drew while the page loads
  }
}

const titleOf = ({ list }) => { const own = list.filter((u) => u.name.startsWith('m_')); return (own.length ? own : list).slice(0, 4).map((u) => u.name.replace('m_', '')).join(' '); };

/** The place of a uniform in a program of the engine. */
class Place {
  constructor(state, name) { this.state = state; this.name = name; this.set = null; this.v = null; this.fresh = false; this.real = undefined; this.sampler = undefined; }
}

/**
 * Puts the queue into the WebGL functions of `P` (WebGL2RenderingContext.prototype). `atOnce` = the programs that the driver makes side by
 * side. `early` = a promise of the [vertex, fragment, feedback, rare] texts that will be needed: they begin as soon as there is a context. One with
 * `rare` = 1 begins only when a draw call of the game needs it (tools/rare.mjs).
 * `after` calls a function when the engine has ended its frame. `collect` = only note the programs that a draw call asks for (tools/programs.mjs).
 */
export function install(P, { atOnce = 16, timer = setTimeout, after = queueMicrotask, early = null, collect = false } = {}) {
  const gl = {};      // the functions of the browser
  for (const k of Object.getOwnPropertyNames(P)) {
    const d = Object.getOwnPropertyDescriptor(P, k);
    if (typeof d.value === 'function') gl[k] = d.value;
  }
  const texts = new WeakMap(), states = new WeakMap(), joined = new Map(), queue = [], running = new Set(), wanted = new Set();
  const counts = { made: 0, works: 0, asked: 0, ready: 0, late: 0, early: 0 };
  const used = [], kept = [], missed = new Set(), made = { n: 0, from: 0, to: 0 };      // `made`: the programs of the loading, ms
  // `spent`: ms of this frame that the first draw calls took, `due`: programs that it left for the next one, `unmeasured`: first draw calls since the last question
  let playing = false, spent = 0, due = 0, unmeasured = 0, over = true;
  // a shader with all its passes -> { colours: its programs for the colours, first: the frame of its first depth, late: the last frame that left out its colours, drawn,
  // flat: it has no light, or it says OWN_DEPTH. Then its colours write the depth and the depth has no draw call of its own: that would cost more than the pixels it saves }
  // `depths`, `depthAt`: its programs for the depth, the last frame that drew with one
  const shaders = new Map(), NEVER = -9, WARY = 6, BLEND = 0x0BE2, CULL = 0x0B44, COLOR = 0x4000, READ = 0x8CA8;
  // `suns`: this frame has a pass for the sun after that of a lamp; `together`: the last one had, so the pass of the lamp does both (passes.js)
  let suns = false, together = false;
  let frame = 0, late = NEVER, bare = NEVER, blend = false, writes = true, fill = false, copied = false;
  // `common`: the last frame with a depth that many simple materials share; `kept`: the last frame that did not go to the screen, `keeps`: how many
  let common = NEVER, keptAt = NEVER, keeps = 0, target = null;
  let current = null, bound = null, asked = null, parallel, rest = 0, away = 0, ticking = false;      // `asked`: { list, fence }: the programs whose end the graphics process works on, `away`: ms that the page had no time for the queue

  // the boxes that ask what walls hide are drawn between the depth and the colours of a picture (occlusion.js): what the context has then
  const occlusion = createOcclusion(gl), card = createCardTime(gl, rendererOf);
  let size = [0, 0], array = null, depth = 0x0203, cull = false, colors = [true, true, true, true];

  const bind = (c, program) => { if (bound !== program) { gl.useProgram.call(c, program); bound = program; } };

  // a program by its text; more owners can come
  function work(c, vertex, fragment, feedback = null) {
    const key = `${hash(vertex)} ${hash(fragment)} ${feedback}`;
    let w = joined.get(key);
    if (!w) {
      joined.set(key, w = new Work(vertex, fragment, feedback));
      w.program = gl.createProgram.call(c);
      w.key = key;
      Object.assign(w, uniformsOf(vertex, fragment));
      counts.works++;
    }
    return w;
  }

  function begin(c) {
    const list = early;
    early = null;
    if (!collect) occlusion.prepare(c);
    list.then((texts) => {
      const most = c.getParameter(c.MAX_UNIFORM_BLOCK_SIZE);
      for (const [vertex, fragment, feedback, rare] of texts) {
        const w = work(c, fit(vertex, most), fit(fragment, most), feedback);
        if (w.kept) continue;
        w.kept = true;
        kept.push(w);
        if (w.step !== NOTED) { missed.delete(w); continue; }      // the engine needed it before the file was here
        w.rare = !!rare && w.wait;
        if (w.rare) continue;
        w.step = ASKED;
        counts.early++;
        queue.push(w);
      }
      wake(c);
    });
  }

  function start(c, w) {
    w.step = RUNNING;
    made.from ||= performance.now();
    w.parts = [[c.VERTEX_SHADER, w.vertex], [c.FRAGMENT_SHADER, w.fragment]].map(([kind, text]) => {
      const part = gl.createShader.call(c, kind);
      gl.shaderSource.call(c, part, text);
      gl.compileShader.call(c, part);
      gl.attachShader.call(c, w.program, part);
      return part;
    });
    if (w.feedback) gl.transformFeedbackVaryings.call(c, w.program, ...w.feedback);
    gl.linkProgram.call(c, w.program);
  }

  const placeOf = (c, w, name) => gl.getUniformLocation.call(c, w.program, name);

  function bindBlock(c, w, name, unit) {
    const i = gl.getUniformBlockIndex.call(c, w.program, name);
    if (i !== ABSENT) gl.uniformBlockBinding.call(c, w.program, i, unit);
  }

  function finish(c, w) {
    const good = gl.getProgramParameter.call(c, w.program, c.LINK_STATUS);
    if (!good && !w.owners.size) {
      // a text of the build that this driver does not take: away with it, the engine makes its own when it needs one
      for (const part of w.parts) gl.deleteShader.call(c, part);
      gl.deleteProgram.call(c, w.program);
      joined.delete(w.key);
      w.step = READY;
      return;
    }
    if (!good) {
      console.error('shader:', gl.getProgramInfoLog.call(c, w.program), ...w.parts.map((x) => gl.getShaderInfoLog.call(c, x)));
    }
    for (const part of w.parts) gl.deleteShader.call(c, part);
    // the browser asks the graphics process once for all places of a program: now it has nothing to do, at the first draw call it has
    gl.getUniformBlockIndex.call(c, w.program, WORLD);
    placeOf(c, w, 'x');
    for (const [name, unit] of w.binds) bindBlock(c, w, name, unit);
    const before = bound;
    bind(c, w.program);
    for (const [name, [set, ...v]] of w.fixed) gl[set].call(c, placeOf(c, w, name), ...v);
    w.vertex = w.fragment = w.parts = null;
    w.step = READY;
    wanted.delete(w);
    counts.ready++;
    if (!playing) { made.n++; made.to = performance.now(); }
    if (!current || states.get(current)?.work !== w) bind(c, before);
  }

  // a draw call needs `w`: with `collect` it goes into the file
  function need(w) {
    if (w.needed) return;
    w.needed = true;
    if (!w.kept) missed.add(w);
    if (collect) used.push([w.vertex, w.fragment, ...(w.feedback ? [w.feedback] : [])]);
  }

  function force(c, w) {
    w.seen = true;
    if (w.step === READY) return;
    need(w);
    if (w.step !== RUNNING) start(c, w);
    running.delete(w);
    const i = queue.indexOf(w);
    if (i >= 0) queue.splice(i, 1);
    finish(c, w);
  }

  // `from`: when it was ordered
  function tick(c, from) {
    ticking = false;
    if (c.isContextLost()) return;
    away = Math.max(away, performance.now() - from);
    if (asked && gl.getSyncParameter.call(c, asked.fence, c.SYNC_STATUS) === c.SIGNALED) {
      const { list, fence } = asked;
      gl.deleteSync.call(c, fence);
      asked = null;
      for (const w of list) if (running.delete(w)) finish(c, w);
    }
    while (queue.length && running.size < (atOnce)) {
      // first what a picture waits for, then what the build promised
      const i = wanted.size ? queue.findIndex((x) => wanted.has(x)) : 0, [w] = queue.splice(Math.max(i, 0), 1);
      if (w.step !== ASKED || !(w.owners.size || w.kept)) continue;
      running.add(w);
      start(c, w);
    }
    if (parallel) {
      for (const w of running) if (gl.getProgramParameter.call(c, w.program, COMPLETED)) { running.delete(w); finish(c, w); }
    } else if (!asked && performance.now() > rest) {
      // This comes only between the frames of the page. While it builds the world a frame is long, and the graphics process had nothing to do
      // in it: so it gets work for as long as the page itself was away.
      const list = [];
      let room = Math.min(Math.max(away, STEP.least), STEP.most);
      for (const w of running) {
        if (!w.owners.size && !w.kept) { running.delete(w); continue; }
        const cost = w.heavy ? STEP.heavy : STEP.light;
        if (list.length && cost > room) break;
        list.push(w);
        room -= cost;
      }
      if (list.length) {
        for (const w of list) gl.validateProgram.call(c, w.program);
        away = 0;
        asked = { list, fence: gl.fenceSync.call(c, c.SYNC_GPU_COMMANDS_COMPLETE, 0) };
      }
    }
    gl.flush.call(c);
    wake(c);
  }

  function wake(c) {
    if (ticking || !(queue.length || running.size || asked)) return;
    parallel ??= TELLS.test(rendererOf(c)) && !!c.getExtension('KHR_parallel_shader_compile');
    ticking = true;
    const from = performance.now();
    timer(() => tick(c, from), 4);
  }

  // may this depth come before the colours? A shader without programs for the colours is the one that the engine takes for the depth of many
  // simple materials: then no colours at all may be late.
  function depthFirst(shader) {
    if (shader.first === NEVER) shader.first = frame;
    if (frame - keptAt <= WARY) return false;
    return shader.colours ? shader.drawn && shader.late < frame - 1 : shader.first < frame - 1 && late < frame - 1;
  }

  function leftOut(s) {
    if (s.pass === 'colour') {
      s.shader.late = late = frame;
      // its depth is in this picture: a black shape, and when a light changes the whole world is one
      if (playing && !blend && keptAt !== frame && (s.shader.depths ? s.shader.depthAt : common) === frame) { keptAt = frame; keeps++; }
    }
    else if (s.pass === 'depth') bare = frame;
  }

  // The driver works again at the first draw call of a program: 15 ms with NVIDIA, 0.2 s on a Mac, and there again for each other form of the
  // vertices. So a frame measures them, and what comes after `BUDGET` ms waits for the next one. While the page loads each new pair of a program and
  // a mesh counts, in the game only a new program: the tiles bring new meshes all the time.
  function isNew(w) {
    if (!w.drawn) return true;
    if (playing) return false;
    const mode = `${blend} ${colors} ${size}`;
    return !w.met.get(mode)?.has(array ?? NONE);
  }
  function met(w) {
    if (!playing) {
      const mode = `${blend} ${colors} ${size}`;
      (w.met.get(mode) ?? w.met.set(mode, new WeakSet()).get(mode)).add(array ?? NONE);
    }
    unmeasured = w.drawn ? unmeasured + 1 : SOME;
    w.drawn = true;
  }
  // On a Mac the first draw call of a program waits for the same compiler that makes the others, up to 1 s: so while the page loads they come after all
  // programs are made
  const held = () => !!parallel && !playing && queue.length + running.size > 0;
  // after the draw call: an answer of the graphics process comes when it is through with all calls before it
  function measure(c) {
    if (unmeasured < (parallel ? 1 : SOME)) return;
    unmeasured = 0;
    const from = performance.now();
    gl.getError.call(c);
    spent += performance.now() - from;
  }

  // before a draw call: false = the program is not ready
  function mayDraw(c) {
    const s = current && states.get(current);
    fill = false;
    if (stays()) return false;
    if (!s) return true;
    const w = s.work;
    if (w.rare && !playing) return false;
    w.seen = true;
    if (w.post) copied = true;
    if (over) {
      over = false;
      frame++;
      together = suns;
      suns = false;
      spent = 0;
      due = 0;
      if (playing) card.begin(c);
      after(() => { over = true; card.end(c); });
    }
    if (s.lights === 'sun') {
      suns = true;
      if (together) return false;
    } else if (s.lights === 'lamp' && s.together !== together) note(s, 'k16_sun', 'uniform1i', [(s.together = together) ? 1 : 0]);
    if (s.pass === 'colour' && frame - keptAt > WARY && occlusion.due(...size)) occlusion.draw(c, { program: bound, array, depth, cull, writes, colors });
    if (s.pass === 'colour' && occlusion.rings(...size)) occlusion.cover(c, { program: bound, array, depth, cull, writes, colors });
    if (s.pass === 'depth' && s.shader.flat && s.shader.colours) return false;
    if (s.pass === 'depth' && w.step === READY && !collect && !depthFirst(s.shader)) { bare = frame; return false; }
    if (w.step !== READY) {
      if (w.wait) {
        leftOut(s);
        if (w.step === NOTED) {
          w.step = ASKED;
          counts.asked++;
          need(w);
          if (!collect) queue.push(w);
          wake(c);
        }
        counts.late++;
        if (!collect) wanted.add(w);
        return false;
      }
      force(c, w);
    }
    if (w.wait && isNew(w)) {
      if (held() || spent > (playing ? BUDGET.game : BUDGET.loading)) {
        if (w.dueAt !== frame) { w.dueAt = frame; due++; }
        leftOut(s);
        return false;
      }
      met(w);
    }
    if (s.pass === 'colour') {
      s.shader.drawn = true;
      fill = (bare === frame || s.shader.flat) && !blend && !writes;      // its depth was left out: the engine thinks that it is there
    } else if (s.pass === 'depth') { if (s.shader.colours) s.shader.depthAt = frame; else common = frame; }
    bind(c, w.program);
    // the same program of the engine as at the last draw call: only what changed since then
    const list = w.last === s ? s.changed : s.used;
    for (let i = 0; i < list.length; i++) {
      const place = list[i], has = w.now.get(place.name);
      if (has === place && !place.fresh) continue;
      w.now.set(place.name, place);
      const known = has && has !== place && !has.fresh && same(has, place);
      place.fresh = false;
      if (known) continue;
      const real = place.real === undefined ? (place.real = placeOf(c, w, place.name)) : place.real;
      if (real) send(c, gl[place.set], real, place.v);
    }
    s.changed.length = 0;
    w.last = s;
    return true;
  }
  function send(c, f, real, v) {
    switch (v.length) {
      case 1: f.call(c, real, v[0]); break;
      case 2: f.call(c, real, v[0], v[1]); break;
      case 3: f.call(c, real, v[0], v[1], v[2]); break;
      default: f.call(c, real, v[0], v[1], v[2], v[3]);
    }
  }
  function same(a, b) {
    const v = a.v, w = b.v;
    if (a.set !== b.set || v.length !== w.length) return false;
    for (let i = 0; i < v.length; i++) if (typeof v[i] === 'object' ? !equal(v[i], w[i]) : v[i] !== w[i]) return false;
    return true;
  }
  function equal(a, b) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
    return true;
  }

  P.createShader = function (type) {
    if (early) begin(this);
    const shader = gl.createShader.call(this, type);
    if (shader) texts.set(shader, { type, text: '' });
    return shader;
  };
  P.shaderSource = function (shader, text) { texts.get(shader).text = text; };
  P.compileShader = function () {};
  P.getShaderParameter = function (shader, what) {
    return what === this.COMPILE_STATUS ? true : gl.getShaderParameter.call(this, shader, what);
  };
  P.attachShader = function (p, shader) {
    let s = states.get(p);
    if (!s) states.set(p, s = { vertex: '', fragment: '', places: new Map(), used: [], changed: [], list: null, blocks: null, feedback: null, work: null, pass: '', shader: null });
    const { type, text } = texts.get(shader);
    if (type === this.VERTEX_SHADER) s.vertex = text;
    else s.fragment = LIGHTLESS.test(text) ? text.replace(SWITCH, 'm_ONLY_DEPTH=true') : text;
  };
  P.detachShader = function () {};
  P.transformFeedbackVaryings = function (p, names, mode) { states.get(p).feedback = [[...names], mode]; };
  P.linkProgram = function (p) {
    const s = states.get(p);
    if (!s) return gl.linkProgram.call(this, p);
    counts.made++;
    const world = !s.feedback && s.fragment.includes(WORLD);
    s.pass = world ? passOf(s.fragment) : '';
    if (s.pass) {
      const key = `${hash(bodyOf(s.vertex))} ${hash(bodyOf(s.fragment.replace('m_ONLY_DEPTH=true', SWITCH)))}`;
      s.shader = shaders.get(key) ?? shaders.set(key, { colours: 0, depths: 0, first: NEVER, depthAt: NEVER, late: NEVER, drawn: false, flat: UNSHADED.test(s.fragment) || OWN_DEPTH.test(s.fragment) }).get(key);
      if (s.pass === 'colour') s.shader.colours++; else if (s.pass === 'depth') s.shader.depths++;
    }
    const last = !world && isLast(s.fragment);
    const text = (world && (plainDepth(s.vertex, s.fragment) ?? join(s.vertex, s.fragment))) || { vertex: s.vertex, fragment: last ? shareOcclusion(s.fragment) : s.fragment, flags: {} };
    const w = s.work = work(this, steady(text.vertex), steady(text.fragment), s.feedback);
    w.post = last;
    for (const [name, on] of Object.entries(text.flags)) note(s, name, 'uniform1i', [on ? 1 : 0]);
    const { k16_base: base, k16_omni: omni } = text.flags;
    s.lights = base === undefined ? '' : base && omni ? 'lamp' : !base && !omni ? 'sun' : '';
    s.list = w.list;
    s.blocks = w.blocks;
    s.vertex = s.fragment = null;
    s.work.owners.add(p);
  };

  function note(s, name, set, v) {
    let place = s.places.get(name);
    if (!place) s.places.set(name, place = new Place(s, name));
    if (!place.set) s.used.push(place);
    place.set = set; place.v = v;
    if (!place.fresh) { place.fresh = true; s.changed.push(place); }
    return place;
  }

  P.getProgramParameter = function (p, what) {
    const s = states.get(p);
    if (s) {
      if (what === this.LINK_STATUS) return true;
      if (what === this.ACTIVE_UNIFORMS) return s.list.length;
      force(this, s.work);
      p = s.work.program;
    }
    return gl.getProgramParameter.call(this, p, what);
  };
  P.getActiveUniform = function (p, i) {
    const s = states.get(p);
    return s ? s.list[i] : gl.getActiveUniform.call(this, p, i);
  };
  P.getUniformLocation = function (p, name) {
    const s = states.get(p);
    if (!s) return gl.getUniformLocation.call(this, p, name);
    let place = s.places.get(name);
    if (!place) s.places.set(name, place = new Place(s, name));
    return place;
  };
  P.getUniformBlockIndex = function (p, name) {
    const s = states.get(p);
    if (!s) return gl.getUniformBlockIndex.call(this, p, name);
    const i = s.blocks.indexOf(name);
    return i < 0 ? ABSENT : i;
  };
  P.uniformBlockBinding = function (p, index, unit) {
    const s = states.get(p);
    if (!s) return gl.uniformBlockBinding.call(this, p, index, unit);
    const w = s.work, name = s.blocks[index];
    if (w.binds.get(name) === unit) return;
    w.binds.set(name, unit);
    if (w.step === READY) bindBlock(this, w, name, unit);      // a program of the build was ready before the engine had it
  };
  for (const k of ['getAttribLocation', 'getActiveAttrib', 'getActiveUniformBlockName', 'getActiveUniformBlockParameter', 'getProgramInfoLog', 'getUniform']) {
    P[k] = function (p, ...rest) {
      const s = states.get(p);
      if (s && k !== 'getProgramInfoLog') force(this, s.work);
      return gl[k].call(this, s ? s.work.program : p, ...rest);
    };
  }
  P.deleteProgram = function (p) {
    const s = p && states.get(p);
    if (s?.work) {
      const w = s.work;
      w.owners.delete(p);
      if (w.last === s) w.last = null;
      if (s.pass === 'colour') s.shader.colours--; else if (s.pass === 'depth') s.shader.depths--;
      if (!w.owners.size) wanted.delete(w);
      for (const [name, place] of w.now) if (place.state === s) w.now.delete(name);
      if (!w.owners.size) { joined.delete(w.key); gl.deleteProgram.call(this, w.program); if (bound === w.program) bound = null; }
      states.delete(p);
      if (current === p) current = null;
    }
    if (bound === p) bound = null;
    gl.deleteProgram.call(this, p);
  };
  P.useProgram = function (p) {
    const s = p && states.get(p);
    current = p;
    if (s?.feedback) { force(this, s.work); bind(this, s.work.program); }      // beginTransformFeedback needs it before the draw call
    else if (!s?.work) bind(this, p);      // the others at the draw call
  };
  // 30 000 of these calls are in a frame: no new array, also not for the arguments (`...v` was 270 KB in a frame), and no call of the driver for a value that is there already
  const isSampler = (place, w) => {
    const type = w.types ??= new Map(w.list.map((u) => [u.name.replace('[0]', ''), u.type]));
    return !!type.get(place.name.replace(/\[\d+\]$/, ''))?.includes('sampler');
  };
  function unit(c, w, name, k, at) {
    // the shadows of the sun and of a lamp have one unit in the engine: here the cube has the next one (glState.js)
    if (name === 'omni_shadow_texture') at = UNITS - 4;
    const was = w.fixed.get(name)?.[1];
    if (was === at || (ArrayBuffer.isView(at) && was?.join() === at.join())) return;
    w.fixed.set(name, [k, at]);
    if (w.step !== READY) return;
    const before = bound;
    bind(c, w.program);
    gl[k].call(c, placeOf(c, w, name), at);
    bind(c, before);
  }
  function changed(place, k) {
    const s = place.state;
    if (!place.set) s.used.push(place);
    place.set = k;
    if (!place.fresh) { place.fresh = true; s.changed.push(place); }
  }
  for (const k of Object.keys(gl)) {
    const [, matrix, size, kind] = /^uniform(Matrix)?(\d)(?:x\d)?(f|i|ui)v?$/.exec(k) ?? [];
    if (!size) continue;
    if (k.endsWith('v')) {
      // (place, [transpose,] memory, from, n): the memory of the engine changes later, so the values are copied
      P[k] = function (place, a, b, c, d) {
        // (the word `arguments` in here would make an object for each call)
        if (!(place instanceof Place)) return d === undefined && c === undefined ? gl[k].call(this, place, a, b) : gl[k].call(this, place, a, b, c, d);
        const w = place.state.work, heap = matrix ? b : a, from = (matrix ? c : b) ?? 0, n = (matrix ? d : c) || heap.length - from;
        if ((place.sampler ??= isSampler(place, w))) { unit(this, w, place.name, k, heap.slice(from, from + n)); return; }
        let copy = place.set === k ? place.v[matrix ? 1 : 0] : null, i = 0;
        if (copy?.length === n) {
          while (i < n && copy[i] === heap[from + i]) i++;
          if (i === n && (!matrix || place.v[0] === a)) return;
        } else {
          copy = new heap.constructor(n);
          place.v = matrix ? [a, copy] : [copy];
        }
        if (matrix) place.v[0] = a;
        for (; i < n; i++) copy[i] = heap[from + i];
        changed(place, k);
      };
    } else {
      const n = +size;
      P[k] = function (place, a, b, c, d) {
        if (!(place instanceof Place)) return gl[k].call(this, place, a, b, c, d);
        const w = place.state.work;
        if ((place.sampler ??= isSampler(place, w))) { unit(this, w, place.name, k, a); return; }
        const v = place.v;
        if (place.set === k && v[0] === a && (n < 2 || v[1] === b) && (n < 3 || v[2] === c) && (n < 4 || v[3] === d)) return;
        if (place.set === k) { v[0] = a; if (n > 1) v[1] = b; if (n > 2) v[2] = c; if (n > 3) v[3] = d; } else place.v = [a, b, c, d].slice(0, n);
        changed(place, k);
      };
    }
  }
  // Nothing goes to the screen in a frame that is wrong: a canvas without a call shows its last picture.
  const stays = () => target === null && keptAt === frame && !over;
  P.bindFramebuffer = function (at, buffer) { if (at !== READ) target = buffer ?? null; gl.bindFramebuffer.call(this, at, buffer); };
  for (const k of ['clear', 'clearBufferfv', 'clearBufferiv', 'clearBufferuiv', 'clearBufferfi']) if (gl[k]) P[k] = function (...a) { if (!stays()) gl[k].apply(this, a); };
  // a function of the browser does not look at the arguments that it has not
  function draw(c, k, x, y, z, u, v, w) {
    if (fill) gl.depthMask.call(c, true);
    gl[k].call(c, x, y, z, u, v, w);
    if (fill) gl.depthMask.call(c, false);
    measure(c);
  }
  // after its last pass the engine copies the depth for things that would be drawn over the picture: this game has none
  P.blitFramebuffer = function (...a) {
    if (copied && !(a[8] & COLOR)) copied = false;
    else if (!stays()) gl.blitFramebuffer.apply(this, a);
  };
  P.depthMask = function (on) { writes = !!on; gl.depthMask.call(this, on); };
  P.depthFunc = function (how) { depth = how; gl.depthFunc.call(this, how); };
  P.colorMask = function (...on) { colors = on; gl.colorMask.apply(this, on); };
  P.viewport = function (x, y, w, h) { size = [w, h]; gl.viewport.call(this, x, y, w, h); };
  P.bindVertexArray = function (a) { array = a; gl.bindVertexArray.call(this, a); };
  P.enable = function (what) { if (what === CULL) cull = true; if (what === BLEND) blend = true; gl.enable.call(this, what); };
  P.disable = function (what) { if (what === CULL) cull = false; if (what === BLEND) blend = false; gl.disable.call(this, what); };
  for (const k of ['drawArraysInstanced', 'drawElementsInstanced']) P[k] = function (x, y, z, u, v) { if (mayDraw(this)) draw(this, k, x, y, z, u, v); };
  for (const k of ['drawArrays', 'drawElements', 'drawRangeElements']) {
    P[k] = function (x, y, z, u, v, w) {
      if (!mayDraw(this)) return;
      if (!alone) here(this);
      draw(this, k, x, y, z, u, v, w);
    };
  }
  // A joined program reads the place of an instance. A mesh has no list of them, so all its vertices get these values: in the
  // middle, white, without own data.
  let alone = false;
  function here(c) {
    alone = true;
    for (let i = 0; i < 3; i++) gl.vertexAttrib4f?.call(c, 12 + i, +(i === 0), +(i === 1), +(i === 2), 0);
    gl.vertexAttribI4ui?.call(c, 15, 0x3C003C00, 0x3C003C00, 0, 0);
  }
  for (const k of ['vertexAttribI4ui', 'vertexAttrib4f']) {
    if (gl[k]) P[k] = function (i, ...v) { if (i >= 12) alone = false; gl[k].call(this, i, ...v); };
  }
  return {
    counts, occlusion,
    /** The programs that a draw call asked for and that are not ready, and the draw calls that the last frame left for the next one. */
    waiting: () => wanted.size + due,
    /** Programs wait for the next picture only. */
    due: () => due > 0 && !held(),
    /** What the graphics card and the page need for a frame (cardTime.js). */
    card,
    /** The frames that did not go to the screen, because something in them was black. */
    keeps: () => keeps,
    /** The programs that the driver made until the first picture: how many, the first and the last ms. */
    made: () => made,
    /** The loading is over. */
    play() { playing = true; },
    /** True = the graphics process ends no program now, and gets none for 0.2 s. */
    quiet() { rest = Math.max(rest, performance.now() + 200); return !asked; },
    /** How good programs.bin is: its programs, those that no draw call used until now, and the programs that it does not have. */
    file: () => ({ inFile: kept.length, notUsed: kept.filter((w) => !w.seen).length, notInFile: missed.size,
      names: [...missed].slice(0, 12).map(titleOf) }),
    /** With `collect`: the [vertex, fragment, feedback] texts. */
    used,
  };
}
