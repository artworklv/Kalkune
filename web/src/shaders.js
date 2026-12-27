// The programs of the graphics card compile beside the game, not in it.
//
// The engine compiles a program where it draws it for the first time and waits for the driver: 0.4 s for a material of the
// world. The first picture has 380 of them, and the engine also makes 4 variants of each shader that nobody draws.
// This file stands between the engine and WebGL. A new program is only noted: the engine gets the answers "compiled" and
// "linked", and the names of the uniforms come from the text. The first draw call asks for the program, the driver compiles
// some of them side by side (KHR_parallel_shader_compile), and until one is ready its draw calls are left out. The loading page
// waits for `waiting()`; later a new effect comes some frames late instead of a stop.
//
// Programs that do not draw the world (canvas, sky, copies, blend shapes) compile at their first use, because one lost
// call can stay visible.
const COMPLETED = 0x91B1, DELETED = 1, NOTED = 0, ASKED = 2, RUNNING = 3, READY = 4;
const WORLD = 'SceneDataBlock', ABSENT = 0xFFFFFFFF;
// the text of a program for the depth only, without its light (ONLY_DEPTH in game/world/depth.gdshaderinc)
const LIGHTLESS = /^#define MODE_RENDER_DEPTH\b/m, SWITCH = 'm_ONLY_DEPTH=false';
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

/** Puts the queue into the WebGL functions of `P` (WebGL2RenderingContext.prototype). `atOnce` = the programs that the driver makes side by side. */
export function install(P, { atOnce = 4, timer = setTimeout } = {}) {
  const gl = {};      // the functions of the browser
  for (const k of Object.getOwnPropertyNames(P)) {
    const d = Object.getOwnPropertyDescriptor(P, k);
    if (typeof d.value === 'function') gl[k] = d.value;
  }
  const texts = new WeakMap(), states = new WeakMap(), queue = [], running = new Set();
  const counts = { made: 0, asked: 0, ready: 0, late: 0 };
  let current = null, bound = null, skip = false, parallel, ticking = false, limit = atOnce, was = 0;

  class Place { constructor(p, name) { this.p = p; this.name = name; } }

  function start(c, p, s) {
    s.step = RUNNING;
    s.parts = [[c.VERTEX_SHADER, s.vertex], [c.FRAGMENT_SHADER, s.fragment]].map(([kind, text]) => {
      const part = gl.createShader.call(c, kind);
      gl.shaderSource.call(c, part, text);
      gl.compileShader.call(c, part);
      gl.attachShader.call(c, p, part);
      return part;
    });
    gl.linkProgram.call(c, p);
  }

  function finish(c, p, s) {
    if (!gl.getProgramParameter.call(c, p, c.LINK_STATUS)) {
      console.error('shader:', gl.getProgramInfoLog.call(c, p), ...s.parts.map((x) => gl.getShaderInfoLog.call(c, x)));
    }
    for (const part of s.parts) gl.deleteShader.call(c, part);
    for (const [index, unit] of s.binds) {
      const i = gl.getUniformBlockIndex.call(c, p, s.blocks[index]);
      if (i !== ABSENT) gl.uniformBlockBinding.call(c, p, i, unit);
    }
    gl.useProgram.call(c, p);
    // the engine keeps the places by number: it gets the real ones, so a call later needs no search
    const known = p.uniformLocsById;
    for (const id in known) if (known[id] instanceof Place) known[id] = place(c, p, known[id]);
    for (const [name, [set, ...rest]] of s.values) gl[set].call(c, gl.getUniformLocation.call(c, p, name), ...rest);
    s.values = s.vertex = s.fragment = s.parts = null;
    s.step = READY;
    counts.ready++;
    if (current === p) { bound = p; skip = false; } else gl.useProgram.call(c, bound);
  }

  const place = (c, p, at) => (at.real === undefined ? (at.real = gl.getUniformLocation.call(c, p, at.name)) : at.real);

  function force(c, p, s) {
    if (s.step === READY) return;
    if (s.step !== RUNNING) start(c, p, s);
    running.delete(p);
    const i = queue.indexOf(p);
    if (i >= 0) queue.splice(i, 1);
    finish(c, p, s);
  }

  function tick(c) {
    ticking = false;
    if (c.isContextLost()) return;
    // a driver that makes one program after the other holds the page for all of them: then fewer at once
    const now = performance.now(), held = now - was;
    if (held > 500) limit = Math.max(1, limit - 1);
    else if (held < 100) limit = Math.min(atOnce, limit + 0.1);
    was = now;
    for (const p of running) {
      const s = states.get(p);
      if (s.step === DELETED) running.delete(p);
      else if (!parallel || gl.getProgramParameter.call(c, p, COMPLETED)) {
        running.delete(p);
        finish(c, p, s);
        if (!parallel) break;
      }
    }
    while (queue.length && running.size < (parallel ? Math.floor(limit) : 1)) {
      const p = queue.shift(), s = states.get(p);
      if (s.step !== ASKED) continue;
      running.add(p);
      start(c, p, s);
    }
    wake(c);
  }

  function wake(c) {
    if (ticking || !(queue.length || running.size)) return;
    parallel ??= !!c.getExtension('KHR_parallel_shader_compile');
    ticking = true;
    if (!running.size) was = performance.now();
    timer(() => tick(c), 4);
  }

  // before a draw call: false = the program is not ready
  function mayDraw(c) {
    if (!skip) return true;
    const s = states.get(current);
    if (s.step === NOTED) {
      s.step = ASKED;
      counts.asked++;
      queue.push(current);
      wake(c);
    }
    counts.late++;
    return false;
  }

  P.createShader = function (type) {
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
    if (!s) states.set(p, s = { step: NOTED, wait: false, real: [], vertex: '', fragment: '', values: new Map(), binds: new Map(), list: null, blocks: null, feedback: null });
    const { type, text } = texts.get(shader);
    if (type === this.VERTEX_SHADER) s.vertex = text;
    else s.fragment = LIGHTLESS.test(text) ? text.replace(SWITCH, 'm_ONLY_DEPTH=true') : text;
  };
  P.detachShader = function () {};
  P.transformFeedbackVaryings = function (p, ...how) {
    states.get(p).feedback = true;
    return gl.transformFeedbackVaryings.call(this, p, ...how);
  };
  P.linkProgram = function (p) {
    const s = states.get(p);
    if (!s) return gl.linkProgram.call(this, p);
    counts.made++;
    s.wait = !s.feedback && s.fragment.includes(WORLD);
    Object.assign(s, uniformsOf(s.vertex, s.fragment));
  };
  P.getProgramParameter = function (p, what) {
    const s = states.get(p);
    if (s && s.step !== READY) {
      if (what === this.LINK_STATUS) return true;
      if (what === this.ACTIVE_UNIFORMS) return s.list.length;
      force(this, p, s);
    }
    return gl.getProgramParameter.call(this, p, what);
  };
  P.getActiveUniform = function (p, i) {
    const s = states.get(p);
    return s && s.step !== READY ? s.list[i] : gl.getActiveUniform.call(this, p, i);
  };
  P.getUniformLocation = function (p, name) {
    const s = states.get(p);
    if (!s || s.step === READY) return gl.getUniformLocation.call(this, p, name);
    return new Place(p, name);
  };
  P.getUniformBlockIndex = function (p, name) {
    const s = states.get(p);
    if (!s || s.step === READY) return gl.getUniformBlockIndex.call(this, p, name);
    const i = s.blocks.indexOf(name);
    return i < 0 ? ABSENT : i;
  };
  P.uniformBlockBinding = function (p, index, unit) {
    const s = states.get(p);
    if (!s || s.step === READY) gl.uniformBlockBinding.call(this, p, index, unit);
    else s.binds.set(index, unit);
  };
  for (const k of ['getAttribLocation', 'getActiveAttrib', 'getActiveUniformBlockName', 'getActiveUniformBlockParameter', 'getProgramInfoLog', 'getUniform']) {
    P[k] = function (p, ...rest) {
      const s = states.get(p);
      if (s && k !== 'getProgramInfoLog') force(this, p, s);
      return gl[k].call(this, p, ...rest);
    };
  }
  P.deleteProgram = function (p) {
    const s = p && states.get(p);
    if (s && s.step !== READY) s.step = DELETED;
    gl.deleteProgram.call(this, p);
  };
  P.useProgram = function (p) {
    const s = p && states.get(p);
    current = p;
    if (s?.feedback) force(this, p, s);      // beginTransformFeedback needs it before the draw call
    skip = !!s && s.step !== READY;
    if (skip) return;
    bound = p;
    gl.useProgram.call(this, p);
  };
  // the values that the engine sets before the program is ready are kept: each name with its last call
  for (const k of Object.keys(gl)) {
    if (!/^uniform(Matrix)?\d/.test(k)) continue;
    P[k] = function (at, ...v) {
      if (!(at instanceof Place)) return gl[k].call(this, at, ...v);
      const s = states.get(at.p);
      if (s.step === READY) return gl[k].call(this, place(this, at.p, at), ...v);
      const heap = v.findIndex((x) => ArrayBuffer.isView(x));
      if (heap >= 0) v.splice(heap, 3, v[heap].slice(v[heap + 1] ?? 0, v[heap + 2] ? (v[heap + 1] ?? 0) + v[heap + 2] : undefined));
      s.values.set(at.name, [k, ...v]);
    };
  }
  for (const k of ['drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements']) {
    P[k] = function (...a) {
      if (skip) {
        const s = states.get(current);
        if (s && !s.wait) force(this, current, s);
        else if (!mayDraw(this)) return;
      }
      gl[k].apply(this, a);
    };
  }
  return {
    counts,
    /** The programs that a draw call asked for and that are not ready. */
    waiting: () => queue.length + running.size,
  };
}
