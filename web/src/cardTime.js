// The time that the graphics card needs for a frame, where the browser gives it (EXT_disjoint_timer_query_webgl2): the size of the picture
// follows it (game/environment/picture_size.gd). A slow processor makes long frames too, and a smaller picture would not help it.
//
// An answer comes some frames later. Nobody waits for one: with `MANY` open questions a frame asks nothing.
// With Metal the browser adds the times of command buffers that wait for one another: 90 ms for a frame, at 60 frames in a second (M1 Pro). So a Mac
// counts as one that does not tell.
const ELAPSED = 0x88BF, DISJOINT = 0x8FBB, MANY = 4, NEW = 0.2, MOST = 100;      // the part of a new answer; ms: one very long frame counts as this

/** `gl` = the functions of the browser (shaders.js). `renderer(c)` = the name that the browser gives to the driver. */
export function createCardTime(gl, renderer) {
  const free = [], open = [];
  let ext, now = null, mean = 0, fresh = false, from = 0, own = 0;

  function read(c) {
    // since the last look the clock of the card jumped (another speed, another program took the card): no open answer is right
    const jumped = open.length && gl.getParameter.call(c, DISJOINT);
    if (jumped) for (const one of open) one.good = false;
    while (open.length && gl.getQueryParameter.call(c, open[0].q, c.QUERY_RESULT_AVAILABLE)) {
      const { q, good } = open.shift(), ms = good ? Math.min(MOST, gl.getQueryParameter.call(c, q, c.QUERY_RESULT) / 1e6) : 0;
      free.push(q);
      if (!ms) continue;
      mean = mean ? mean + NEW * (ms - mean) : ms;
      fresh = true;
    }
  }

  return {
    /** The browser gives the engine a frame. */
    start() { from = performance.now(); },
    /** Before the first draw call of a frame. */
    begin(c) {
      if (ext === undefined) ext = /Metal/.test(renderer(c)) ? null : gl.getExtension.call(c, 'EXT_disjoint_timer_query_webgl2');
      if (!ext) return;
      read(c);
      if (open.length >= MANY) return;
      now = free.pop() ?? gl.createQuery.call(c);
      gl.beginQuery.call(c, ELAPSED, now);
    },
    /** After the last one. */
    end(c) {
      own += NEW * (performance.now() - from - own);
      if (!now) return;
      gl.endQuery.call(c, ELAPSED);
      open.push({ q: now, good: true });
      now = null;
    },
    /** The smoothed time of a frame in ms; 0 = no new answer since the last call, -1 = this browser does not tell it. */
    ms() {
      if (!ext) return -1;
      const out = fresh ? mean : 0;
      fresh = false;
      return out;
    },
    /** The smoothed ms that the page itself works in a frame. */
    page: () => own,
  };
}
