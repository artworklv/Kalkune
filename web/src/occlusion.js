// What walls hide is not drawn (occlusion.js of the old game): the engine draws all that is in the view, also what stands behind a house.
//
// The game gives boxes (game/core/occlusion.gd): a house, a section of it, a tile of the territory, a person. After the depth of a frame
// and before its colours each box is drawn without colour and depth, in a query that tells if a sample of it passed the depth
// test. The answer comes 1 or 2 frames later. A box without a sample in `HIDE_AFTER` answers in a row is hidden, and the camera of the game
// leaves its things out. A box with a parent that is hidden is not asked.
//
// What keeps the picture right, as in the old game:
// - An answer tells only about the part of a box that was in the view of its frame. When the whole box was in that view, the answer is
//   true for each direction from that place. Else the box stays hidden only while its part in the view of now was in that view too.
// - A hidden house or tile is asked in each frame, a hidden part of a house in each second one, and the box is `PAD` larger than its things (more when it is far away, and when the camera moves).
// - The camera in a box or near it, a fast camera, `hold`: nothing is hidden.
//
// In Firefox each question for an answer waits for the graphics process: 133 of them took 6 ms of a frame. The page finds this by the time they take. Then a
// fence tells when all answers of a frame are there, each is asked once, and the boxes are asked half as often. So an answer comes some frames later: the
// boxes get larger by the way that the camera goes in this time.
//
// A sight with a black ring (the BTR, the binoculars) shows only round fields. `mask`: the nearest depth lies on the rest before the colours of the picture, so no ground, sky or smoke
// is made there. It comes after the questions: the ring hides nothing for them, and what it covers shows in the frame in which the sight goes.
const PAD = 0.25, FAR_PAD = 0.02;      // m, and m for each m to the box: who runs past a corner 13 m away does not see a far house come late
const STILL = 0.004, SIDE = 0.19;      // … for a camera that stands: 2 to 4 pixels (with 0.02 the yard behind a hill was drawn from 630 m), and more for each m that it goes in a frame
const NEAR = 0.6;                      // m: the camera is nearer than this
const HIDE_AFTER = 2;
const STALE = 8;                       // frames: an older answer hides nothing
const HIDDEN_EVERY = 2;                // a hidden box in another one; a house or a tile alone is asked in each frame
const VISIBLE_EVERY = 4;               // a box that shows is asked each 4th frame
const FAST = 0.8;                      // m in one frame: a jump or a fast car
const DEAR = 3, SURE = 60;             // ms in a frame that the answers take, and so many frames: they are dear
const HALF = 2;                        // dear answers: a box is asked so many times less often
const LATER = 5;                       // … and frames from a change to its answer that the size of the box makes good
const COLUMNS = 512;                   // of the picture, in the mask: never less than the field is free
const VIEWS = 16;                      // the last views that are kept
const EDGE = 1e-4;

const VERTEX = `#version 300 es
in vec3 corner;
uniform mat4 see;
uniform vec3 lo;
uniform vec3 hi;
void main() {
	gl_Position = see * vec4(mix(lo, hi, corner), 1.0);
	gl_Position.z = max(gl_Position.z, -gl_Position.w);      // what is behind the end of the view counts as being there
}`;
const FRAGMENT = '#version 300 es\nvoid main() {}', SAME = new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
const CUBE = [0, 2, 1, 1, 2, 3, 4, 5, 6, 5, 7, 6, 0, 1, 4, 1, 5, 4, 2, 6, 3, 3, 6, 7, 0, 4, 2, 2, 4, 6, 1, 3, 5, 3, 7, 5];

/** The triangles (x, y, 1) of all that is outside of the round fields: `r` = their radius, `side` = from the middle to the middle of a field, both in heights of the picture. */
export function ringOf(r, side, aspect) {
  const out = [];
  for (let i = 0; i < COLUMNS; i++) {
    const a = 2 * i / COLUMNS - 1, b = a + 2 / COLUMNS;
    let free = 0;
    for (const middle of side ? [-side, side] : [0]) {
      const x0 = a * aspect / 2 - middle, x1 = b * aspect / 2 - middle, near = x0 > 0 ? x0 : x1 < 0 ? x1 : 0;
      free = Math.max(free, 2 * Math.sqrt(Math.max(0, r * r - near * near)));
    }
    if (free < 1) for (const [lo, hi] of free ? [[free, 1], [-1, -free]] : [[-1, 1]]) out.push(a, lo, 1, b, lo, 1, b, hi, 1, a, lo, 1, b, hi, 1, a, hi, 1);
  }
  return new Float32Array(out);
}

/** Which boxes are hidden, without the graphics card: `ask` gets the boxes of a frame, `answer` their results. */
export function createCells() {
  const cells = new Map(), views = Array.from({ length: VIEWS }, () => ({ frame: -1 }));
  let frame = 0, gen = 0, now = views[0], held = true, half = 1;

  /** `lo`, `hi` = the corners of its things in the world; `parent` = the number of another box or −1. */
  function set(id, parent, x0, y0, z0, x1, y1, z1) {
    const o = cells.get(id) ?? { id, hidden: false, pending: null, askAt: -1, askWhole: false, rect: null };
    // (the answers for its old place do not count)
    cells.set(id, Object.assign(o, { parent, box: [x0, y0, z0, x1, y1, z1], zero: 0, last: -99, at: -1, whole: false, gen: -1 }));
  }

  // These run for each box in each frame: no new array, `Math.hypot` makes some too.
  const length = (x, y) => Math.sqrt(x * x + y * y), length3 = (x, y, z) => Math.sqrt(x * x + y * y + z * z);
  const away = ({ box: b }, e) => length3(Math.max(b[0] - e[0], 0, e[0] - b[3]), Math.max(b[1] - e[1], 0, e[1] - b[4]), Math.max(b[2] - e[2], 0, e[2] - b[5]));
  const seen = new Float64Array(3);
  /** The place in the view `v`: right, up, back. The next call writes into the same array. */
  function inView({ eye: e, turn: t }, x, y, z) {
    const dx = x - e[0], dy = y - e[1], dz = z - e[2];
    for (let k = 0; k < 3; k++) seen[k] = dx * t[3 * k] + dy * t[3 * k + 1] + dz * t[3 * k + 2];
    return seen;
  }

  /** The rectangle round the part of the box before the camera, as x / depth and y / depth: [x0, x1, y0, y1], and `whole`: all of it is in the view. null = nothing is. */
  const corners = new Float64Array(24), edge = new Float64Array(4);
  function add(x, y, z) {
    const u = -x / z, w = -y / z;
    if (u < edge[0]) edge[0] = u;
    if (u > edge[1]) edge[1] = u;
    if (w < edge[2]) edge[2] = w;
    if (w > edge[3]) edge[3] = w;
  }
  function rectOf(o) {
    const b = o.box;
    const { eye: e, turn: t, tx, ty } = now, near = -now.near, c = corners, wx = (b[3] - b[0]) / 2, wy = (b[4] - b[1]) / 2, wz = (b[5] - b[2]) / 2;
    const m = inView(now, b[0] + wx, b[1] + wy, b[2] + wz), mx = m[0], my = m[1], mz = m[2], round = length3(wx, wy, wz);
    if (mz - round > near || Math.abs(mx) + tx * mz > round * length(1, tx) || Math.abs(my) + ty * mz > round * length(1, ty)) return null;
    let whole = true;
    edge[0] = edge[2] = Infinity;
    edge[1] = edge[3] = -Infinity;
    for (let i = 0; i < 8; i++) {
      const dx = b[i & 1 ? 3 : 0] - e[0], dy = b[i & 2 ? 4 : 1] - e[1], dz = b[i & 4 ? 5 : 2] - e[2];
      for (let k = 0; k < 3; k++) c[3 * i + k] = dx * t[3 * k] + dy * t[3 * k + 1] + dz * t[3 * k + 2];
    }
    for (let i = 0; i < 8; i++) {
      const x = c[3 * i], y = c[3 * i + 1], z = c[3 * i + 2];
      if (z < near) add(x, y, z); else whole = false;
      for (let bit = 1; bit < 8; bit <<= 1) {
        const q = 3 * (i | bit);
        if (q === 3 * i || (z < near) === (c[q + 2] < near)) continue;
        const part = (near - z) / (c[q + 2] - z);
        add(x + part * (c[q] - x), y + part * (c[q + 1] - y), near);
      }
    }
    whole &&= edge[0] > -tx && edge[1] < tx && edge[2] > -ty && edge[3] < ty;
    const x0 = Math.max(edge[0], -tx), x1 = Math.min(edge[1], tx), y0 = Math.max(edge[2], -ty), y1 = Math.min(edge[3], ty);
    if (x0 > x1 || y0 > y1) return null;
    const out = o.round ??= { x0: 0, x1: 0, y0: 0, y1: 0, whole: false };
    out.x0 = x0; out.x1 = x1; out.y0 = y0; out.y1 = y1; out.whole = whole;
    return out;
  }

  // The view `v` of an earlier frame in the view of now: `quad` = its corners as x / depth and y / depth, `slab` = how far the step of the eye moved
  // each of its sides outward (m): what is in such a slab was not in it. false = it is not before this camera.
  function relate(v) {
    if (v.seen === frame) return v.ok;
    v.seen = frame;
    v.ok = false;
    const t = v.turn, e = now.eye, quad = v.quad ??= new Float64Array(8), slab = v.slab ??= new Float64Array(4);
    for (let i = 0; i < 4; i++) {
      const x = i === 1 || i === 2 ? v.tx : -v.tx, y = i >= 2 ? v.ty : -v.ty;
      const p = inView(now, e[0] + x * t[0] + y * t[3] - t[6], e[1] + x * t[1] + y * t[4] - t[7], e[2] + x * t[2] + y * t[5] - t[8]);
      if (p[2] > -0.05) return false;
      quad[2 * i] = -p[0] / p[2];
      quad[2 * i + 1] = -p[1] / p[2];
    }
    const d = inView(v, e[0], e[1], e[2]), hx = length(1, v.tx), hy = length(1, v.ty);
    slab[0] = Math.max(0, (d[2] * v.ty - d[1]) / hy);
    slab[1] = Math.max(0, (d[2] * v.tx + d[0]) / hx);
    slab[2] = Math.max(0, (d[2] * v.ty + d[1]) / hy);
    slab[3] = Math.max(0, (d[2] * v.tx - d[0]) / hx);
    return v.ok = true;
  }

  // what of the box is in the view of now was in the view of its last answer
  function covered(o) {
    const v = views[o.at % VIEWS], r = o.rect;
    if (v.frame !== o.at || !relate(v)) return false;
    if (!r) return true;
    const k = 1.1 * (1 + now.tx * now.tx + now.ty * now.ty) / Math.max(0.3, away(o, now.eye));
    for (let i = 0; i < 4; i++) {
      const j = (i + 1) & 3, q = v.quad, ax = q[2 * i], ay = q[2 * i + 1], ex = q[2 * j] - ax, ey = q[2 * j + 1] - ay;
      if (ex * ((ex > 0 ? r.y0 : r.y1) - ay) - ey * ((ey > 0 ? r.x1 : r.x0) - ax) < (v.slab[i] * k - EDGE) * length(ex, ey)) return false;
    }
    return true;
  }
  const hides = (o) => o.zero >= HIDE_AFTER && frame - o.last <= STALE && (o.whole || covered(o));

  /**
   * A new frame with the camera at `eye`, `turn` = its axes right, up, back; `tx`, `ty` = the tangents of half its field of view.
   * Gives the boxes that change ([id, hidden], …) and those to ask ([box, lo, hi], …).
   */
  function step(eye, turn, tx, ty, near, hold = false) {
    const was = now;
    now = views[++frame % VIEWS];
    Object.assign(now, { frame, eye, turn, tx, ty, near, seen: -1, ok: false });
    const way = Math.hypot(eye[0] - (was.eye?.[0] ?? 1e9), eye[1] - was.eye?.[1], eye[2] - was.eye?.[2]), later = half > 1 ? LATER * Math.min(way, FAST) : 0;
    held = hold || way > FAST;
    const aside = Math.min(FAR_PAD, STILL + SIDE * way);
    if (held) { gen++; for (const o of cells.values()) o.zero = 0; }
    const changes = [], ask = [];
    const look = (o) => {
      if (o.doneAt === frame) return o.done;
      const parent = cells.get(o.parent);
      let hidden = false;
      o.doneAt = frame;
      o.done = false;
      if (parent && look(parent)) hidden = true;
      else if (!held) {
        const far = away(o, eye);
        if (far > NEAR) {
          o.rect = rectOf(o);
          hidden = hides(o);
          if (o.rect && !o.pending && ((hidden && (frame + o.id) % (half * (o.parent < 0 ? 1 : HIDDEN_EVERY)) === 0) || (!hidden && o.zero > 0 && o.zero < HIDE_AFTER) || (!hidden && (frame + o.id) % (half * VISIBLE_EVERY) === 0))) {
            const pad = Math.max(PAD, aside * far) + later, b = o.box;
            ask.push([o, [b[0] - pad, b[1] - pad, b[2] - pad], [b[3] + pad, b[4] + pad, b[5] + pad]]);
          }
        }
      }
      if (hidden !== o.hidden) { o.hidden = hidden; changes.push([o.id, hidden]); }
      return o.done = hidden;
    };
    for (const o of cells.values()) look(o);
    return { changes, ask };
  }
  return {
    cells, set, step,
    drop(id) { cells.delete(id); },
    /** The answers are dear: fewer questions. */
    spare() { half = HALF; },
    /** The query of `o` begins in this frame. */
    asked(o) { o.askAt = frame; o.askWhole = o.rect.whole; o.gen = gen; },
    answer(o, seen) {
      if (o.gen !== gen) return;
      o.last = frame + 1;      // it counts from the next frame
      o.zero = seen ? 0 : o.zero + 1;
      o.at = o.askAt;
      o.whole = o.askWhole;
    },
  };
}

/** The queries: `gl` = the functions of the browser (shaders.js). */
export function createOcclusion(gl) {
  const cells = createCells(), free = [], open = [];
  let due = null, program = null, array = null, places = null, busy = 0;
  const ring = { r: 0, side: 0, w: 0, h: 0, due: false, array: null, buffer: null, count: 0 };      // the mask of a sight
  const counts = { asked: 0, hidden: 0, dear: false };      // dear: the answers take long in this browser

  // the driver begins with it; nobody waits for it here
  function prepare(c) {
    program = gl.createProgram.call(c);
    for (const [kind, text] of [[c.VERTEX_SHADER, VERTEX], [c.FRAGMENT_SHADER, FRAGMENT]]) {
      const s = gl.createShader.call(c, kind);
      gl.shaderSource.call(c, s, text);
      gl.compileShader.call(c, s);
      gl.attachShader.call(c, program, s);
    }
    gl.bindAttribLocation.call(c, program, 0, 'corner');
    gl.linkProgram.call(c, program);
  }

  function make(c) {
    if (!program) prepare(c);
    places = ['see', 'lo', 'hi'].map((n) => gl.getUniformLocation.call(c, program, n));
    array = points(c, gl.createBuffer.call(c), Float32Array.from(CUBE.flatMap((i) => [i & 1, (i >> 1) & 1, i >> 2])));
  }
  function fill(c, buffer, data) {
    const was = gl.getParameter.call(c, c.ARRAY_BUFFER_BINDING);
    gl.bindBuffer.call(c, c.ARRAY_BUFFER, buffer);
    gl.bufferData.call(c, c.ARRAY_BUFFER, data, c.STATIC_DRAW);
    gl.bindBuffer.call(c, c.ARRAY_BUFFER, was);
  }
  function points(c, buffer, data) {
    const out = gl.createVertexArray.call(c), was = gl.getParameter.call(c, c.ARRAY_BUFFER_BINDING);
    gl.bindVertexArray.call(c, out);
    gl.bindBuffer.call(c, c.ARRAY_BUFFER, buffer);
    gl.bufferData.call(c, c.ARRAY_BUFFER, data, c.STATIC_DRAW);
    gl.enableVertexAttribArray.call(c, 0);
    gl.vertexAttribPointer.call(c, 0, 3, c.FLOAT, false, 0, 0);
    gl.bindBuffer.call(c, c.ARRAY_BUFFER, was);
    return out;
  }
  function restore(c, state) {
    gl.colorMask.call(c, ...state.colors);
    gl.depthMask.call(c, state.writes);
    gl.depthFunc.call(c, state.depth);
    if (state.cull) gl.enable.call(c, c.CULL_FACE);
    gl.bindVertexArray.call(c, state.array);
    gl.useProgram.call(c, state.program);
  }

  function take({ c, o, q }) {
    cells.answer(o, !!gl.getQueryParameter.call(c, q, c.QUERY_RESULT));
    o.pending = null;
    free.push(q);
  }
  function read() {
    const from = performance.now();
    for (let i = open.length - 1; i >= 0; i--) {
      const { c, q } = open[i];
      if (!gl.getQueryParameter.call(c, q, c.QUERY_RESULT_AVAILABLE)) continue;
      take(open[i]);
      open.splice(i, 1);
    }
    busy = Math.max(0, busy + (performance.now() - from > DEAR ? 1 : -1));
    if (busy < SURE) return;
    counts.dear = true;
    cells.spare();
  }
  // the questions of a frame stand one after the other in `open`, the last one has the fence
  function readBehindFence() {
    for (let end; (end = open.findIndex((one) => one.fence)) >= 0;) {
      const { c, fence } = open[end];
      if (gl.getSyncParameter.call(c, fence, c.SYNC_STATUS) !== c.SIGNALED) return;
      gl.deleteSync.call(c, fence);
      for (const one of open.splice(0, end + 1)) take(one);
    }
  }

  return {
    counts, cells, prepare,
    /** The picture shows only round fields (`ringOf`). r = 0: all of it. */
    mask(r, side) { Object.assign(ring, { r, side, count: 0 }); },
    /** The colours of the picture of this frame begin, and it has a ring. */
    rings: (w, h) => ring.due && ring.w === w && ring.h === h,
    /** Before that draw call; `state` as in `draw`. */
    cover(c, state) {
      ring.due = false;
      if (!array) make(c);
      if (!ring.count) {
        const data = ringOf(ring.r, ring.side, ring.w / ring.h);
        if (ring.array) fill(c, ring.buffer, data); else ring.array = points(c, ring.buffer = gl.createBuffer.call(c), data);
        ring.count = data.length / 3;
      }
      gl.useProgram.call(c, program);
      gl.bindVertexArray.call(c, ring.array);
      gl.uniformMatrix4fv.call(c, places[0], false, SAME);
      gl.uniform3f.call(c, places[1], 0, 0, 0);
      gl.uniform3f.call(c, places[2], 1, 1, 1);
      gl.colorMask.call(c, false, false, false, false);
      gl.depthMask.call(c, true);
      gl.depthFunc.call(c, c.ALWAYS);
      gl.disable.call(c, c.CULL_FACE);
      gl.drawArrays.call(c, c.TRIANGLES, 0, ring.count);
      restore(c, state);
    },
    /** Of the size of the picture whose depth the boxes wait for. */
    due: (w, h) => due !== null && due.w === w && due.h === h,
    /**
     * Each frame, when the camera has its place: e = the eye, r, u, b = its axes right, up, back; `w`, `h` = the pixels of the picture.
     * Gives the boxes that change: "3 -7" = 3 is hidden now, 7 (as −8: 0 has no sign) shows again.
     */
    frame(ex, ey, ez, rx, ry, rz, ux, uy, uz, bx, by, bz, tx, ty, near, far, w, h, hold) {
      ring.due = ring.r > 0;
      if (ring.w !== w || ring.h !== h) Object.assign(ring, { w, h, count: 0 });
      if (counts.dear) readBehindFence(); else read();
      const { changes, ask } = cells.step([ex, ey, ez], [rx, ry, rz, ux, uy, uz, bx, by, bz], tx, ty, near, hold);
      // the engine turns the depth round (1 is near) and draws a picture for a texture upside down
      const A = (far + near) / (far - near), B = 2 * far * near / (far - near), X = 1 / tx, Y = -1 / ty, at = (x, y, z) => -(x * ex + y * ey + z * ez);
      const see = new Float32Array([X * rx, Y * ux, A * bx, -bx, X * ry, Y * uy, A * by, -by, X * rz, Y * uz, A * bz, -bz, X * at(rx, ry, rz), Y * at(ux, uy, uz), A * at(bx, by, bz) + B, -at(bx, by, bz)]);
      due = ask.length ? { ask, see, w, h } : null;
      return changes.map(([id, hidden]) => (hidden ? id : -id - 1)).join(' ');
    },
    /** The depth of the picture is there: `state` = what the context has now { program, array, depth, cull, writes, colors }. */
    draw(c, state) {
      const { ask, see } = due;
      due = null;
      if (!array) make(c);
      gl.useProgram.call(c, program);
      gl.bindVertexArray.call(c, array);
      gl.uniformMatrix4fv.call(c, places[0], false, see);
      gl.colorMask.call(c, false, false, false, false);
      gl.depthMask.call(c, false);
      gl.depthFunc.call(c, c.GEQUAL);
      gl.disable.call(c, c.CULL_FACE);
      for (const [o, lo, hi] of ask) {
        const q = free.pop() ?? gl.createQuery.call(c);
        gl.uniform3f.call(c, places[1], ...lo);
        gl.uniform3f.call(c, places[2], ...hi);
        gl.beginQuery.call(c, c.ANY_SAMPLES_PASSED_CONSERVATIVE, q);
        gl.drawArrays.call(c, c.TRIANGLES, 0, 36);
        gl.endQuery.call(c, c.ANY_SAMPLES_PASSED_CONSERVATIVE);
        o.pending = q;
        cells.asked(o);
        open.push({ c, o, q });
      }
      counts.asked = ask.length;
      if (counts.dear) open.at(-1).fence = gl.fenceSync.call(c, c.SYNC_GPU_COMMANDS_COMPLETE, 0);
      restore(c, state);
    },
  };
}
