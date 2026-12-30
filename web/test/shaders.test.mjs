import { expect, test } from 'bun:test';
import { steady } from '../src/passes.js';
import { install, uniformsOf } from '../src/shaders.js';

// a WebGL2 with a slow driver: a program is ready when the test says so. `renderer` = the name that a browser gives to the driver
function card({ renderer = 'ANGLE (NVIDIA, OpenGL 4.5.0)', wait = 0, ...options } = {}) {
  const calls = [];
  let ends = [];
  class GL {
    VERTEX_SHADER = 1; FRAGMENT_SHADER = 2; COMPILE_STATUS = 3; LINK_STATUS = 4; ACTIVE_UNIFORMS = 5;
    done = new Set(); bad = false;
    isContextLost() { return false; }
    SYNC_STATUS = 6; SIGNALED = 7;
    getExtension(name) { if (name.includes('timer')) return null; if (name === 'KHR_parallel_shader_compile') calls.push(['parallel']); return {}; }
    MAX_UNIFORM_BLOCK_SIZE = 8;
    getParameter(what) { return what === 8 ? 16384 : renderer; }
    validateProgram(p) { ends.push(p); calls.push(['end', p]); }
    fenceSync() { const before = ends; ends = []; return { before }; }
    getSyncParameter(f) { return f.before.every((p) => this.done.has(p)) ? 7 : 0; }
    deleteSync() {}
    flush() {}
    getError() { for (const end = performance.now() + wait; performance.now() < end;); return 0; }
    createShader(type) { return { type }; }
    shaderSource(s, text) { s.text = text; }
    compileShader() {}
    getShaderParameter() { return true; }
    deleteShader() {}
    createProgram() { return {}; }
    attachShader(p, s) { p[s.type] = s.text; }
    detachShader() {}
    transformFeedbackVaryings(p, ...how) { p.writes = how; }
    linkProgram(p) { p.linked = true; if (!p[1].includes('corner')) calls.push(['link', p]); }      // not the program of occlusion.js
    bindAttribLocation() {}
    getProgramParameter(p, what) { return what === 0x91B1 ? this.done.has(p) : what === this.LINK_STATUS ? !p[2]?.includes('BROKEN') : 0; }
    getActiveUniform() {}
    getProgramInfoLog() { return ''; }
    getUniformLocation(p, name) { return p[2].includes(`${name};`) ? { p, name } : null; }
    getUniformBlockIndex(p, name) { return p[2].includes(name) ? 7 : 0xFFFFFFFF; }
    uniformBlockBinding(p, i, unit) { calls.push(['block', i, unit]); }
    deleteProgram() {}
    useProgram(p) { this.now = p; }
    uniform1i(at, v) { calls.push(['uniform1i', at?.name, v, this.now === at?.p]); }
    uniformMatrix4fv(at, turned, heap, from, n) { calls.push(['uniformMatrix4fv', at?.name, [...heap].slice(from, n && from + n)]); }
    enable() {}
    disable() {}
    depthMask(on) { this.writes = on; }
    drawArrays() { calls.push(['draw', this.now, ...(this.writes === undefined ? [] : [this.writes])]); }
    bindFramebuffer() {}
    clear() { calls.push(['clear']); }
    drawElements() { calls.push(['draw', this.now]); }
  }
  const timers = [], queue = install(GL.prototype, { atOnce: 2, timer: (f) => timers.push(f), after: (f) => timers.push(f), ...options }), gl = new GL();
  const program = (fragment) => {
    const p = gl.createProgram();
    for (const [type, text] of [[1, 'void main() {}'], [2, fragment]]) {
      const s = gl.createShader(type);
      gl.shaderSource(s, text);
      gl.compileShader(s);
      expect(gl.getShaderParameter(s, gl.COMPILE_STATUS)).toBe(true);
      gl.attachShader(p, s);
    }
    gl.linkProgram(p);
    expect(gl.getProgramParameter(p, gl.LINK_STATUS)).toBe(true);
    return p;
  };
  return { gl, calls, queue, program, tick: () => timers.splice(0).forEach((f) => f()) };
}
const WORLD = 'uniform SceneDataBlock {\n vec4 a; } b;\nuniform highp mat4 turn;\nuniform sampler2D picture;\n';

test('the uniforms come from the text, also those that an #ifdef removes', () => {
  const { list, blocks } = uniformsOf('#define MANY 12\nuniform highp vec4 a;\nuniform uint b[MANY];\nlayout(std140) uniform Data { //x\n vec4 z; } data;', '#ifdef X\nuniform sampler2D c;\n#endif\nuniform vec4 d[3];');
  expect(list.map((u) => [u.name, u.size])).toEqual([['a', 1], ['b[0]', 12], ['c', 1], ['d[0]', 3]]);
  expect(blocks).toEqual(['Data']);
});

test('a program that nobody draws never reaches the driver', () => {
  const { gl, calls, program, queue } = card();
  gl.useProgram(program(WORLD));
  gl.useProgram(null);
  expect(calls).toEqual([]);
  expect(queue.waiting()).toBe(0);
});

test('draw calls of the world are left out until the program is ready, then it has the values that the engine gave', () => {
  const { gl, calls, program, queue, tick } = card(), p = program(WORLD);
  gl.useProgram(p);
  gl.uniform1i(gl.getUniformLocation(p, 'picture'), 3);
  gl.uniform1i(gl.getUniformLocation(p, 'gone'), 9);
  gl.uniformBlockBinding(p, gl.getUniformBlockIndex(p, 'SceneDataBlock'), 2);
  const heap = new Float32Array([0, 1, 2, 3]), turn = gl.getUniformLocation(p, 'turn');
  gl.uniformMatrix4fv(turn, false, heap, 1, 2);
  heap.fill(9);                                   // the engine uses its memory again
  gl.drawElements();
  expect(queue.waiting()).toBe(1);
  tick();
  gl.drawElements();
  expect(calls.map(([k]) => k)).toEqual(['link', 'end']);
  const made = calls.splice(0)[0][1];
  gl.done.add(made);
  tick();
  expect(queue.waiting()).toBe(0);
  gl.drawElements();                              // the engine does not select the program again
  expect(calls).toContainEqual(['block', 7, 2]);
  expect(calls).toContainEqual(['uniform1i', 'picture', 3, true]);
  expect(calls).toContainEqual(['uniformMatrix4fv', 'turn', [1, 2]]);
  expect(calls.at(-1)).toEqual(['draw', made]);
  gl.uniformMatrix4fv(turn, false, heap, 0, 1);
  gl.drawElements();
  expect(calls.slice(-2)).toEqual([['uniformMatrix4fv', 'turn', [9]], ['draw', made]]);
});

test('a program that does not draw the world is ready at its first draw call', () => {
  const { gl, calls, program } = card(), p = program('uniform sampler2D source;\n');
  gl.useProgram(p);
  gl.uniform1i(gl.getUniformLocation(p, 'source'), 1);
  gl.drawArrays();
  const made = calls[0][1];
  expect(calls).toEqual([['link', made], ['uniform1i', 'source', 1, true], ['draw', made]]);
});

test('another program that is ready draws while one waits', () => {
  const { gl, calls, program, tick } = card(), slow = program(WORLD), ready = program('void main() {}');
  gl.useProgram(slow);
  gl.drawArrays();
  gl.useProgram(ready);
  gl.drawArrays();
  const own = calls[0][1];
  tick();
  gl.done.add(calls.filter(([k]) => k === 'link').at(-1)[1]);
  tick();
  gl.drawArrays();
  expect(calls.filter(([k]) => k === 'draw')).toEqual([['draw', own], ['draw', own]]);
});

test('a program with transform feedback is ready before its draw call', () => {
  const { gl, calls } = card(), p = gl.createProgram();
  for (const type of [1, 2]) {
    const s = gl.createShader(type);
    gl.shaderSource(s, WORLD);
    gl.attachShader(p, s);
  }
  gl.transformFeedbackVaryings(p, ['out_vertex'], 1);
  gl.linkProgram(p);
  gl.useProgram(p);
  expect(gl.now).toBe(calls.find(([k]) => k === 'link')[1]);
  expect(gl.now.writes).toEqual([['out_vertex'], 1]);
});

test('the programs of the depth have no light', () => {
  const { gl, calls, program, tick } = card(), p = program(`#define MODE_RENDER_DEPTH\n${WORLD}const bool m_ONLY_DEPTH=false;\n`);
  gl.useProgram(p);
  gl.drawArrays();
  tick();
  expect(calls[0][1][2]).toContain('m_ONLY_DEPTH=true');
});

// the lines of the shader of Godot 4.7 where passes.js cuts
const defines = (names) => names.map((n) => `#define ${n}\n`).join(''), MODE = /^MODE_|^USE_INSTANCING/;
const HEAD = (names) => `#version 300 es\n${defines(names.filter((n) => !MODE.test(n)))}\n#define MAX_GLOBAL_SHADER_UNIFORMS 256\n${defines(names.filter((n) => MODE.test(n)))}\n#define samplerExternalOES sampler2D\nprecision highp int;\n`;
const vertexOf = (names) => `${HEAD(names)}uniform SceneDataBlock { vec4 a; } b;
#if defined(ADDITIVE_OMNI) || defined(ADDITIVE_SPOT)
uniform lowp uint positional_shadow_index;
#else // ADDITIVE_DIRECTIONAL

struct DirectionalShadowData { vec4 a; };
uniform lowp uint directional_shadow_index;
#endif
out highp vec4 shadow_coord;
void main() {
#ifdef USE_ADDITIVE_LIGHTING
#if defined(ADDITIVE_OMNI) || defined(ADDITIVE_SPOT)
	// Apply normal bias at draw time to avoid issues
#else // ADDITIVE_DIRECTIONAL
	vec3 base_normal_bias = vec3(0.0);
#endif // !(defined(ADDITIVE_OMNI) || defined(ADDITIVE_SPOT))
#endif // USE_ADDITIVE_LIGHTING
}`;
const fragmentOf = (names) => `${HEAD(names)}uniform SceneDataBlock { vec4 a; } b;
uniform highp mat4 world_transform;
#if !defined(DISABLE_LIGHT_DIRECTIONAL) || (!defined(ADDITIVE_OMNI) && !defined(ADDITIVE_SPOT)) || defined(USE_SUN_SCATTER)
#if defined(USE_ADDITIVE_LIGHTING) && (!defined(ADDITIVE_OMNI) && !defined(ADDITIVE_SPOT))
uniform highp sampler2DShadow directional_shadow_atlas; // texunit:-3
#endif
#endif
uniform highp samplerCubeShadow omni_shadow_texture;
#if defined(ADDITIVE_OMNI) || defined(ADDITIVE_SPOT)
#else // ADDITIVE_DIRECTIONAL
struct DirectionalShadowData { vec4 a; };
#endif
#if !defined(ADDITIVE_OMNI)
float sample_shadow() { return 1.0; }
#endif
in highp vec4 shadow_coord;
void main() {
	vec3 albedo = vec3(1.0);
	vec3 backlight = vec3(0.0);
#ifdef BASE_PASS
#else // !BASE_PASS
	frag_color = vec4(0.0, 0.0, 0.0, alpha);
#endif
#if !defined(ADDITIVE_OMNI) && !defined(ADDITIVE_SPOT)

#ifndef SHADOWS_DISABLED
#endif
#endif // !defined(ADDITIVE_OMNI) && !defined(ADDITIVE_SPOT)

#ifdef ADDITIVE_OMNI
	float omni_shadow = 1.0f;
#endif // ADDITIVE_OMNI

#ifdef ADDITIVE_SPOT
	float spot_shadow = 1.0f;
#endif
	frag_color.rgb += additive_light_color;
}`;

const maker = (gl) => (names) => {
    const p = gl.createProgram();
    for (const [type, text] of [[1, vertexOf(names)], [2, fragmentOf(names)]]) {
      const s = gl.createShader(type);
      gl.shaderSource(s, text);
      gl.attachShader(p, s);
    }
    gl.linkProgram(p);
    return p;
  };

test('the light passes of a shader share one program and each keeps its values', () => {
  const { gl, calls, queue, tick } = card(), make = maker(gl);
  const lamp = make(['USE_RADIANCE_MAP', 'BASE_PASS', 'USE_ADDITIVE_LIGHTING', 'ADDITIVE_OMNI', 'DISABLE_LIGHT_DIRECTIONAL']), other = make(['DISABLE_LIGHT_OMNI', 'USE_ADDITIVE_LIGHTING', 'ADDITIVE_OMNI', 'DISABLE_LIGHT_DIRECTIONAL']);
  expect(queue.counts).toMatchObject({ made: 2, works: 1 });
  const at = (p) => gl.getUniformLocation(p, 'world_transform');
  gl.useProgram(lamp);
  gl.uniform1i(gl.getUniformLocation(lamp, 'omni_shadow_texture'), 29);
  gl.uniformMatrix4fv(at(lamp), false, new Float32Array([1]), 0, 1);
  gl.drawArrays();
  gl.useProgram(other);
  gl.uniformMatrix4fv(at(other), false, new Float32Array([2]), 0, 1);
  gl.drawArrays();
  expect(queue.waiting()).toBe(1);
  tick();
  const program = calls[0][1];
  gl.done.add(program);
  tick();
  calls.length = 0;
  const what = () => calls.splice(0).map(([k, name, v]) => (k === 'draw' ? 'draw' : `${name}=${v}`));
  gl.drawArrays();
  expect(what().slice(-2)).toEqual(['world_transform=2', 'draw']);
  gl.drawArrays();
  expect(what()).toEqual(['draw']);
  gl.useProgram(lamp);
  gl.drawArrays();
  expect(what()).toContain('world_transform=1');
  gl.useProgram(other);
  gl.uniformMatrix4fv(at(other), false, new Float32Array([3]), 0, 1);
  gl.drawArrays();
  expect(what()).toContain('world_transform=3');
  expect(gl.now).toBe(program);
});

test('the pass of a lamp does the light of the sun too, and only while the engine draws a pass for the sun', () => {
  const { gl, calls, tick } = card(), make = maker(gl);
  const lamp = make(['BASE_PASS', 'USE_ADDITIVE_LIGHTING', 'ADDITIVE_OMNI']), sun = make(['DISABLE_LIGHT_OMNI', 'USE_ADDITIVE_LIGHTING']);
  const frame = (...list) => {
    tick();
    calls.length = 0;
    for (const p of list) { gl.useProgram(p); gl.drawArrays(); }
    return calls.filter(([k, name]) => k === 'draw' || name === 'k16_sun').map(([k, name, v]) => (k === 'draw' ? 'draw' : `${name}=${v}`));
  };
  frame(lamp, sun);
  tick();
  gl.done.add(calls.find(([k]) => k === 'link')[1]);
  expect(frame(lamp, sun)).toEqual(['k16_sun=1', 'draw']);
  expect(frame(lamp, sun)).toEqual(['draw']);
  frame(lamp);      // the option for the shadows is off now
  expect(frame(lamp)).toEqual(['k16_sun=0', 'draw']);
  frame(sun);
  frame(lamp, sun);
  expect(frame(lamp, sun)).toEqual(['draw']);
});

test('the programs of the build begin before the engine asks, and the engine gets them', async () => {
  const { gl, calls, program, queue, tick } = card({ early: Promise.resolve([['void main() {}', WORLD]]) });
  program('void main() {}');                      // the first program of the engine: there is a context
  await Promise.resolve();
  tick();
  const early = calls.find(([k]) => k === 'link')[1];
  expect(queue.waiting()).toBe(0);               // no picture waits for it yet
  gl.done.add(early);
  tick();
  const p = program(WORLD);
  gl.uniformBlockBinding(p, gl.getUniformBlockIndex(p, 'SceneDataBlock'), 2);
  gl.useProgram(p);
  gl.uniform1i(gl.getUniformLocation(p, 'picture'), 3);
  expect(calls).toContainEqual(['block', 7, 2]);  // it was ready before the engine said where its data is
  expect(calls).toContainEqual(['uniform1i', 'picture', 3, true]);
  gl.drawArrays();
  expect(calls.at(-1)).toEqual(['draw', early]);
  expect(queue.file()).toMatchObject({ inFile: 1, notUsed: 0, notInFile: 0 });
  expect(calls.filter(([k]) => k === 'link').length).toBe(1);
  expect(queue.counts.early).toBe(1);
});

test('a program that the engine needed before the file was here counts as one of the file, and is made once', async () => {
  const canvas = 'uniform sampler2D source;\n', { gl, calls, program, queue, tick } = card({ early: Promise.resolve([['void main() {}', canvas]]) });
  gl.useProgram(program(canvas));
  gl.drawArrays();
  expect(queue.file()).toMatchObject({ inFile: 0, notInFile: 1 });
  await Promise.resolve();
  tick();
  expect(queue.file()).toMatchObject({ inFile: 1, notUsed: 0, notInFile: 0 });
  expect(calls.filter(([k]) => k === 'link').length).toBe(1);
});

test('with `collect` the page notes the programs and compiles none', () => {
  const { gl, calls, program, queue } = card({ collect: true });
  gl.useProgram(program(WORLD));
  gl.drawArrays();
  gl.drawArrays();
  expect(calls).toEqual([]);
  expect(queue.waiting()).toBe(0);
  expect(queue.used).toEqual([['void main() {}', WORLD]]);
});

test('a program that is not in the file comes before the others of the file, and those hold nobody', async () => {
  const old = ['a', 'b', 'c'].map((x) => ['void main() {}', `// ${x}\n${WORLD}`]);
  const { gl, calls, program, queue, tick } = card({ atOnce: 1, early: Promise.resolve(old) });
  const p = program(WORLD);
  await Promise.resolve();
  tick();                                         // the first of the file is with the driver
  gl.useProgram(p);
  gl.drawArrays();
  expect(queue.waiting()).toBe(1);
  gl.done.add(calls[0][1]);
  tick();
  const links = calls.filter(([k]) => k === 'link');
  expect(links[1][1][2]).toBe(WORLD);
  gl.done.add(links[1][1]);
  tick();
  gl.drawArrays();
  expect(calls.at(-1)).toEqual(['draw', links[1][1]]);
  expect(queue.waiting()).toBe(0);
  expect(queue.file()).toMatchObject({ inFile: 3, notUsed: 3, notInFile: 1 });
});

test('a text of the file that the driver refuses is gone, and nothing uses its program', async () => {
  const { gl, calls, program, queue, tick } = card({ early: Promise.resolve([['void main() {}', `BROKEN ${WORLD}`]]) });
  program('void main() {}');
  await Promise.resolve();
  tick();
  gl.done.add(calls[0][1]);
  tick();
  expect(gl.now).toBe(undefined);
  const p = program(WORLD);
  gl.useProgram(p);
  gl.drawArrays();
  expect(queue.waiting()).toBe(1);
});

test('a frame ends the first use of programs when the driver was slow, the others come in the next frames', () => {
  const { gl, calls, program, queue, tick } = card({ atOnce: 9, wait: 60 }), list = ['a', 'b', 'c'].map((x) => program(`// ${x}\n${WORLD}`));
  const picture = () => { calls.length = 0; for (const p of list) { gl.useProgram(p); gl.drawArrays(); } return calls.filter(([k]) => k === 'draw').length; };
  picture();
  tick();
  for (const [k, p] of calls) if (k === 'link') gl.done.add(p);
  for (let i = 0; i < 3; i++) tick();
  expect(picture()).toBe(2);                      // 2 x 60 ms are over the 100 ms of the loading
  expect(queue.waiting()).toBe(1);               // the picture is not complete
  tick();                                         // the frame is over
  expect(picture()).toBe(3);
  expect(queue.waiting()).toBe(0);
  // in the game a frame has 20 ms
  queue.play();
  list.push(...['d', 'e'].map((x) => program(`// ${x}\n${WORLD}`)));
  tick();
  picture();
  tick();
  for (const [k, p] of calls) if (k === 'link') gl.done.add(p);
  for (let i = 0; i < 2; i++) tick();
  expect(picture()).toBe(4);
});

const ends = (calls) => calls.splice(0).filter(([k]) => k === 'end').length;
test('OpenGL ends one heavy program at a time or 3 light ones, more after a long frame of the page, and none while somebody reads a picture', async () => {
  const early = [...['a', 'b', 'c', 'd', 'e', 'f', 'g'].map((x) => `// ${x}\n${WORLD}`), ...['h', 'i', 'j', 'k'].map((x) => `#define MODE_UNSHADED\n// ${x}\n${WORLD}`)].map((f) => ['void main() {}', f]);
  const { gl, calls, program, queue, tick } = card({ atOnce: 16, early: Promise.resolve(early) });
  program('void main() {}');
  await Promise.resolve();
  const done = () => { for (const [k, p] of calls) if (k === 'end') gl.done.add(p); }, turn = () => { tick(); done(); return ends(calls); };
  tick();
  done();
  expect(calls.some(([k]) => k === 'parallel')).toBe(false);
  expect(ends(calls)).toBe(1);
  expect(queue.quiet()).toBe(false);             // from now on it gets no other program for 0.2 s
  tick();
  expect(ends(calls)).toBe(0);
  expect(queue.quiet()).toBe(true);
  await Bun.sleep(220);                          // the page builds something: the graphics process gets as much work
  expect(turn()).toBe(2);
  await Bun.sleep(600);                          // but the tab never stands for more than 0.4 s
  expect(turn()).toBe(4);
  expect(turn()).toBe(3);
  expect(turn()).toBe(1);
});

test('with Metal the first draw calls come after all programs are made, in the game at once', async () => {
  const early = ['a', 'b'].map((x) => ['void main() {}', `// ${x}\n${WORLD}`]);
  const { gl, calls, program, queue, tick } = card({ renderer: 'ANGLE (Apple, ANGLE Metal Renderer: Apple M1 Pro)', early: Promise.resolve(early) });
  const p = program(early[0][1]);
  await Promise.resolve();
  gl.getProgramParameter = ((f) => function (x, what) { return what === 0x91B1 ? this.done.has(x) : f.call(this, x, what); })(gl.getProgramParameter);
  tick();
  const [first, second] = calls.filter(([k]) => k === 'link').map(([, x]) => x);
  expect(calls.some(([k]) => k === 'parallel')).toBe(true);
  expect(calls.some(([k]) => k === 'end')).toBe(false);
  gl.done.add(first);
  tick();
  gl.useProgram(p);
  gl.drawArrays();
  expect(calls.some(([k]) => k === 'draw')).toBe(false);
  expect(queue.waiting()).toBe(1);
  expect(queue.due()).toBe(false);               // another picture would not show more
  gl.done.add(second);
  tick();
  expect(queue.due()).toBe(true);
  gl.drawArrays();
  expect(calls.at(-1)).toEqual(['draw', first]);
});

test('a rare program of the file does not hold the first picture, and a draw call of the game gets it at once', async () => {
  const [often, rare] = ['often', 'rare'].map((x) => `// ${x}\n${WORLD}`), { gl, calls, program, queue, tick } = card({ early: Promise.resolve([['void main() {}', often, null], ['void main() {}', rare, null, 1]]) });
  const list = [often, rare].map(program), made = () => calls.filter(([k]) => k === 'link').map(([, p]) => p), drawn = () => calls.filter(([k]) => k === 'draw').length;
  const picture = () => { for (const p of list) { gl.useProgram(p); gl.drawArrays(); } };
  await Promise.resolve();
  tick();
  picture();                                     // the grains of the loading
  tick();
  expect([made().map((p) => p[2]), queue.waiting()]).toEqual([[often], 1]);
  gl.done.add(made()[0]);
  tick();
  picture();
  expect([queue.waiting(), drawn(), made().length]).toEqual([0, 1, 1]);
  queue.play();
  picture();
  tick();
  expect(made().map((p) => p[2])).toEqual([often, rare]);
  gl.done.add(made()[1]);
  tick();
  picture();
  expect([queue.waiting(), drawn()]).toEqual([0, 4]);
});

test('a program of the canvas that the build knows needs no compiler at its first draw call', async () => {
  const canvas = 'uniform sampler2D source;\n', { gl, calls, program, tick } = card({ early: Promise.resolve([['void main() {}', canvas]]) });
  program('void main() {}');
  await Promise.resolve();
  tick();
  gl.done.add(calls[0][1]);
  tick();
  const p = program(canvas);
  calls.length = 0;
  gl.useProgram(p);
  gl.drawArrays();
  expect(calls.map(([k]) => k)).toEqual(['draw']);
});

test('the file has the programs that write a buffer, and those of the canvas fit a card with small blocks', async () => {
  const canvas = (n) => `#define MAX_LIGHTS ${n}\nuniform sampler2D source;\n`, write = 'out vec4 out_vertex;\n';
  const { gl, calls, program, queue, tick } = card({ early: Promise.resolve([['void main() {}', canvas(256)], ['void main() {}', write, [['out_vertex'], 1]]]) });
  program('void main() {}');
  await Promise.resolve();
  tick();
  for (const [k, p] of calls) if (k === 'link') gl.done.add(p);
  tick(); tick();
  gl.useProgram(program(canvas(64)));
  gl.drawArrays();
  const p = gl.createProgram();
  for (const [type, text] of [[1, 'void main() {}'], [2, write]]) { const s = gl.createShader(type); gl.shaderSource(s, text); gl.attachShader(p, s); }
  gl.transformFeedbackVaryings(p, ['out_vertex'], 1);
  gl.linkProgram(p);
  gl.useProgram(p);
  expect(gl.now.writes).toEqual([['out_vertex'], 1]);
  expect(queue.file()).toMatchObject({ inFile: 2, notUsed: 0, notInFile: 0 });
});

test('a loop with a constant end stays a loop for the driver', () => {
  const body = 'for (int m_i=0;(m_i < 7);m_i++) {}\nfor (int m_i=0;(m_i < m_count);m_i++) {}\n';
  expect(steady(`x\nprecision highp int;\n${body}`)).toBe(`x\nprecision highp int;\nuniform int k16_zero;\n${body.replace('m_i < 7', 'm_i < (7 + k16_zero)')}`);
  expect(steady(body)).toBe(body);               // without the place for the uniform the text stays
});

test('a value that the program has already does not go to the driver again, a new one always does', () => {
  const { gl, calls, program, tick } = card(), a = program(WORLD), b = program(WORLD), at = (p) => gl.getUniformLocation(p, 'turn');
  const draw = (p, x) => { gl.useProgram(p); if (x !== undefined) gl.uniformMatrix4fv(at(p), false, new Float32Array([x]), 0, 1); gl.drawElements(); };
  draw(a, 1); draw(b, 2);
  tick();
  gl.done.add(calls[0][1]);
  tick();
  const seen = () => calls.splice(0).filter(([k]) => k === 'uniformMatrix4fv').map(([, , v]) => v[0]);
  seen();
  draw(a, 1); draw(a, 1); draw(a);
  expect(seen()).toEqual([1]);
  draw(b);
  expect(seen()).toEqual([2]);
  draw(b, 5); draw(a, 5);
  expect(seen()).toEqual([5]);                   // a and b use one program: it has the 5
  draw(a, 6); draw(b);
  expect(seen()).toEqual([6, 5]);
});

test('a thing whose colours are not ready leaves no black shape: its depth comes with its colours', () => {
  const { gl, calls, program, tick } = card(), of = (names) => program(`${HEAD(names)}${WORLD}`);
  const depth = of(['MODE_RENDER_DEPTH ', 'USE_INSTANCING ']), colour = of(['BASE_PASS', 'USE_ADDITIVE_LIGHTING']);
  // a frame of the engine: the depth first, then the colours without a new depth
  const frame = () => {
    calls.length = 0;
    gl.depthMask(true);
    gl.useProgram(depth);
    gl.drawArrays();
    gl.depthMask(false);
    gl.useProgram(colour);
    gl.drawArrays();
    tick();
    return calls.filter(([k]) => k === 'draw').map(([, p, writes]) => [p[2].includes('MODE_RENDER_DEPTH') ? 'depth' : 'colour', writes]);
  };
  frame();
  const [slow, fast] = [colour, depth].map((p) => calls.find(([k, made]) => k === 'link' && made[2].includes('MODE_RENDER_DEPTH') === (p === depth))[1]);
  gl.done.add(fast);
  frame();
  for (let i = 0; i < 4; i++) expect(frame()).toEqual([]);
  gl.done.add(slow);
  frame();
  expect(frame()).toEqual([['colour', true]]);      // it brings its depth itself
  expect(gl.writes).toBe(false);
  frame();
  expect(frame()).toEqual([['depth', true], ['colour', false]]);
});

test('a frame with a black shape does not go to the screen, and the next ones draw no depth first', () => {
  const { gl, calls, program, queue, tick } = card(), of = (names, x = '') => program(`${HEAD(names)}${WORLD}${x}`);
  const depth = of(['MODE_RENDER_DEPTH ']), colour = of(['BASE_PASS', 'USE_ADDITIVE_LIGHTING']), dark = of(['USE_ADDITIVE_LIGHTING', 'BASE_PASS', 'DISABLE_FOG']), screen = program('void main() {}');
  let which = colour;
  const frame = () => {
    calls.length = 0;
    gl.bindFramebuffer(0x8D40, {});
    for (const [p, writes] of [[depth, true], [which, false]]) { gl.depthMask(writes); gl.useProgram(p); gl.drawArrays(); }
    gl.bindFramebuffer(0x8D40, null);
    gl.clear();
    gl.useProgram(screen);
    gl.drawArrays();
    tick();
    const out = calls.filter(([k]) => k === 'draw' || k === 'clear').map(([k, p]) => (k === 'clear' ? 'clear' : !p[2].includes(WORLD) ? 'screen' : p[2].includes('MODE_RENDER_DEPTH') ? 'depth' : 'colour'));
    for (const [k, p] of calls) if (k === 'link' && p !== late) gl.done.add(p);
    return out;
  };
  let late = null;
  for (let i = 0; i < 8; i++) frame();
  queue.play();
  expect(frame()).toEqual(['depth', 'colour', 'clear', 'screen']);
  which = dark;                                   // a light comes: another program for the same thing
  gl.done.add = () => {};
  expect(frame()).toEqual(['depth']);
  expect(frame()).toEqual(['clear', 'screen']);  // the thing is missing, what is behind it shows
  expect(queue.keeps()).toBe(1);
});

test.each([['without light', 'MODE_UNSHADED', ''], ['that says OWN_DEPTH', null, 'const bool m_OWN_DEPTH = true;\n']])('a material %s has no depth of its own: its colours write it', (_, define, text) => {
  const { gl, calls, program, tick } = card(), of = (names) => program(`${HEAD(names.filter(Boolean))}${text}${WORLD}`);
  const depth = of(['MODE_RENDER_DEPTH ', define]), colour = of(['BASE_PASS', 'USE_ADDITIVE_LIGHTING', define]);
  const frame = () => {
    calls.length = 0;
    gl.depthMask(true);
    gl.useProgram(depth);
    gl.drawArrays();
    gl.depthMask(false);
    gl.useProgram(colour);
    gl.drawArrays();
    tick();
    return calls.filter(([k]) => k === 'draw').map(([, p, writes]) => [p[2].includes('MODE_RENDER_DEPTH') ? 'depth' : 'colour', writes]);
  };
  frame();
  for (const [, p] of calls.filter(([k]) => k === 'link')) gl.done.add(p);
  for (let i = 0; i < 4; i++) frame();
  expect(frame()).toEqual([['colour', true]]);
  expect(gl.writes).toBe(false);
});
