import { expect, test } from 'bun:test';
import { install, uniformsOf } from '../src/shaders.js';

// a WebGL2 with a slow driver: a program is ready when the test says so
function card() {
  const calls = [];
  class GL {
    VERTEX_SHADER = 1; FRAGMENT_SHADER = 2; COMPILE_STATUS = 3; LINK_STATUS = 4; ACTIVE_UNIFORMS = 5;
    done = new Set(); bad = false;
    isContextLost() { return false; }
    getExtension() { return {}; }
    createShader(type) { return { type }; }
    shaderSource(s, text) { s.text = text; }
    compileShader() {}
    getShaderParameter() { return true; }
    deleteShader() {}
    createProgram() { return {}; }
    attachShader(p, s) { p[s.type] = s.text; }
    detachShader() {}
    transformFeedbackVaryings() {}
    linkProgram(p) { p.linked = true; calls.push(['link', p]); }
    getProgramParameter(p, what) { return what === 0x91B1 ? this.done.has(p) : what === this.LINK_STATUS ? true : 0; }
    getActiveUniform() {}
    getProgramInfoLog() { return ''; }
    getUniformLocation(p, name) { return p[2].includes(`${name};`) ? { p, name } : null; }
    getUniformBlockIndex(p, name) { return p[2].includes(name) ? 7 : 0xFFFFFFFF; }
    uniformBlockBinding(p, i, unit) { calls.push(['block', i, unit]); }
    deleteProgram() {}
    useProgram(p) { this.now = p; }
    uniform1i(at, v) { calls.push(['uniform1i', at?.name, v, this.now === at?.p]); }
    uniformMatrix4fv(at, turned, heap, from, n) { calls.push(['uniformMatrix4fv', at?.name, [...heap].slice(from, n && from + n)]); }
    drawArrays() { calls.push(['draw', this.now]); }
    drawElements() { calls.push(['draw', this.now]); }
  }
  const timers = [], queue = install(GL.prototype, { atOnce: 2, timer: (f) => timers.push(f) }), gl = new GL();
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
  expect(calls).toEqual([['link', p]]);
  gl.done.add(p);
  tick();
  expect(queue.waiting()).toBe(0);
  expect(calls.slice(1)).toEqual([['block', 7, 2], ['uniform1i', 'picture', 3, true], ['uniform1i', undefined, 9, false], ['uniformMatrix4fv', 'turn', [1, 2]]]);
  gl.drawElements();                              // the engine does not select the program again
  expect(calls.at(-1)).toEqual(['draw', p]);
  gl.uniformMatrix4fv(turn, false, heap, 0, 1);
  expect(calls.at(-1)).toEqual(['uniformMatrix4fv', 'turn', [9]]);
});

test('a program that does not draw the world is ready at its first draw call', () => {
  const { gl, calls, program } = card(), p = program('uniform sampler2D source;\n');
  gl.useProgram(p);
  gl.uniform1i(gl.getUniformLocation(p, 'source'), 1);
  gl.drawArrays();
  expect(calls).toEqual([['link', p], ['uniform1i', 'source', 1, true], ['draw', p]]);
});

test('another program that is ready draws while one waits', () => {
  const { gl, calls, program, tick } = card(), slow = program(WORLD), ready = program('void main() {}');
  gl.useProgram(slow);
  gl.drawArrays();
  gl.useProgram(ready);
  gl.drawArrays();
  gl.done.add(slow);
  tick();
  tick();
  gl.drawArrays();
  expect(calls.filter(([k]) => k === 'draw')).toEqual([['draw', ready], ['draw', ready]]);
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
  expect(calls.some(([k]) => k === 'link')).toBe(true);
  expect(gl.now).toBe(p);
});

test('the programs of the depth have no light', () => {
  const { gl, program, tick } = card(), p = program(`#define MODE_RENDER_DEPTH\n${WORLD}const bool m_ONLY_DEPTH=false;\n`);
  gl.useProgram(p);
  gl.drawArrays();
  tick();
  expect(p[2]).toContain('m_ONLY_DEPTH=true');
});
