// A canvas without pixels, for the app: it takes the calls of a 2D context that map/ground.js makes and gives triangles,
// which Godot draws (game/map/ground.gd). It knows only what ground.js uses, and throws at all else: a new call in
// ground.js fails in the tests and does not look different in the app without a word.
// What a canvas does and a row of triangles does not:
// - a path with holes or one that crosses itself: libtess cuts it into triangles that do not overlap;
// - a transparent line covers itself once: its parts are joined to one area (few parts), or drawn opaque into a
//   group that has the transparency (many parts; GROUP below);
// - `clip()`: the group of the line has the area of the clip as its mask.
// The bytes of `sheet.bytes()` are records [kind, uint32][bytes of the body, uint32][body], all numbers little endian,
// floats and uint32 of 4 bytes:
//   PIXELS  id, w, h, flags (1 = with mipmaps), then w * h RGBA, the colours multiplied by the alpha
//   DRAWING id, w, h, 0, then records MESH and GROUP: a picture that Godot draws once, on a clear ground
//   MESH    texture (0 = none), flags (1 = repeat, 2 = nearest pixel), vertices nv, indices ni,
//           then nv points (x, y), nv colours (r, g, b, a; with a texture multiplied by a), with a texture nv (u, v), ni indices
//   GROUP   vertices mv and indices mi of the mask, nv, ni, then the colour (r, g, b, a), mv points and mi indices of the
//           mask, nv points and ni indices of the line: the line is drawn opaque, and it shows in the mask with the alpha a
// A picture comes once, before the first record that uses it.
import libtess from 'libtess/libtess.cat.js';      // the small file of the package fails in Bun

export const PIXELS = 1, DRAWING = 2, MESH = 3, GROUP = 4;
const REPEAT = 1, NEAREST = 2, MIPMAPS = 1;
const MARGIN = 3;                // px round the canvas that are drawn
const FINE = 0.15;               // px: a shorter edge is left out
const CURVE = 0.06;              // px: an arc is so near to its circle
const JOINED = 600;              // parts of a transparent line: up to this number they become one area
const MOST = 30000;              // vertices of a record

const { gluEnum: GLU, windingRule: RULE, primitiveType: KIND } = libtess;
const RULES = { nonzero: RULE.GLU_TESS_WINDING_NONZERO, evenodd: RULE.GLU_TESS_WINDING_ODD };

/** Triangles that do not overlap for the area of `rings` (flat arrays of x, y): { points, indices }. */
export function triangles(rings, rule = 'nonzero') {
  const points = [], indices = [], tess = new libtess.GluTesselator();
  tess.gluTessCallback(GLU.GLU_TESS_VERTEX, (v) => { if (v.i < 0) { v.i = points.length / 2; points.push(v[0], v[1]); } indices.push(v.i); });
  tess.gluTessCallback(GLU.GLU_TESS_BEGIN, (kind) => { if (kind !== KIND.GL_TRIANGLES) throw new Error(`pen: primitive ${kind}`); });
  tess.gluTessCallback(GLU.GLU_TESS_EDGE_FLAG, () => {});         // with it, all primitives are single triangles
  tess.gluTessCallback(GLU.GLU_TESS_COMBINE, (at) => { const v = [at[0], at[1], 0]; v.i = -1; return v; });
  tess.gluTessCallback(GLU.GLU_TESS_ERROR, (code) => { throw new Error(`pen: libtess ${code}`); });
  tess.gluTessNormal(0, 0, 1);
  tess.gluTessProperty(GLU.GLU_TESS_WINDING_RULE, RULES[rule]);
  tess.gluTessBeginPolygon(null);
  for (const p of rings) {
    tess.gluTessBeginContour();
    for (let i = 0; i < p.length; i += 2) { const v = [p[i], p[i + 1], 0]; v.i = -1; tess.gluTessVertex(v, v); }
    tess.gluTessEndContour();
  }
  tess.gluTessEndPolygon();
  return { points, indices };
}

const area = (p) => { let a = 0; for (let i = 0, j = p.length - 2; i < p.length; j = i, i += 2) a += p[j] * p[i + 1] - p[i] * p[j + 1]; return a / 2; };

/** `p` without the points that are nearer than FINE to the point before. */
function thin(p, closed) {
  const out = [p[0], p[1]];
  for (let i = 2; i < p.length; i += 2) {
    const dx = p[i] - out.at(-2), dy = p[i + 1] - out.at(-1);
    if (dx * dx + dy * dy >= FINE * FINE) out.push(p[i], p[i + 1]);
  }
  if (closed) while (out.length > 2 && (out.at(-2) - out[0]) ** 2 + (out.at(-1) - out[1]) ** 2 < FINE * FINE) out.length -= 2;
  else if (p.length > 2 && out.length >= 4 && (out.at(-2) !== p.at(-2) || out.at(-1) !== p.at(-1))) { out[out.length - 2] = p.at(-2); out[out.length - 1] = p.at(-1); }
  return out;
}

/** The part of a ring in a box (Sutherland and Hodgman): the number of turns round each point in the box stays. */
function cut(p, x0, y0, x1, y1) {
  for (const [axis, limit, sign] of [[0, x0, 1], [0, x1, -1], [1, y0, 1], [1, y1, -1]]) {
    const out = [];
    for (let i = 0, j = p.length - 2; i < p.length; j = i, i += 2) {
      const a = (p[j + axis] - limit) * sign, b = (p[i + axis] - limit) * sign;
      if ((a < 0) !== (b < 0)) { const t = a / (a - b); out.push(p[j] + t * (p[i] - p[j]), p[j + 1] + t * (p[i + 1] - p[j + 1])); }
      if (b >= 0) out.push(p[i], p[i + 1]);
    }
    p = out;
    if (p.length < 6) return [];
  }
  return p;
}

function colour(css) {
  let m = /^#([0-9a-f]{6})$/i.exec(css);
  if (m) { const n = parseInt(m[1], 16); return [(n >> 16) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255, 1]; }
  m = /^rgba?\(([^)]+)\)$/.exec(css);
  if (!m) throw new Error(`pen: colour ${css}`);
  const [r, g, b, a = 1] = m[1].split(',').map(Number);
  return [r / 255, g / 255, b / 255, a];
}

/** The steps of an arc of `angle` with the radius `r` px. */
const steps = (r, angle) => Math.max(1, Math.ceil(Math.abs(angle) / (2 * Math.acos(1 - Math.min(1, CURVE / r)))));

class Pattern {
  constructor(sheet) { this.sheet = sheet; this.m = [1, 0, 0, 1, 0, 0]; }
  setTransform({ a, b, c, d, e, f }) { this.m = [a, b, c, d, e, f]; }
}
class Gradient {
  constructor(x0, y0, x1, y1) { Object.assign(this, { x0, y0, x1, y1, stops: [] }); }
  addColorStop(t, css) { this.stops.push([t, colour(css)]); }
  at(x, y) {
    const dx = this.x1 - this.x0, dy = this.y1 - this.y0, t = Math.min(1, Math.max(0, ((x - this.x0) * dx + (y - this.y0) * dy) / (dx * dx + dy * dy))), s = this.stops;
    let i = 1;
    while (i < s.length - 1 && s[i][0] < t) i++;
    const k = Math.min(1, Math.max(0, (t - s[i - 1][0]) / (s[i][0] - s[i - 1][0] || 1)));
    return s[i - 1][1].map((v, c) => v + (s[i][1][c] - v) * k);
  }
}

let last = 0;
/** What ground.js gets for a canvas. */
export class Sheet {
  constructor(width, height) { Object.assign(this, { width, height, id: ++last, pixels: null, sent: false, pen: null }); }
  getContext() { return (this.pen ??= new Pen(this)); }

  /** The records of this picture; the pictures that it uses and that Godot has not got yet come first. */
  bytes() {
    const out = [];
    for (const r of this.pen.records) if (r.sheet && !r.sheet.sent) r.sheet.define(out);
    this.pen.write(out);
    const all = new Uint8Array(out.reduce((n, part) => n + part.byteLength, 0));
    let at = 0;
    for (const part of out) { all.set(new Uint8Array(part.buffer, part.byteOffset, part.byteLength), at); at += part.byteLength; }
    return all;
  }

  define(out) {
    this.sent = true;
    const { width: w, height: h, id } = this;
    if (this.pixels) {
      const px = new Uint8Array(w * h * 4), from = this.pixels;
      for (let i = 0; i < px.length; i += 4) { const a = from[i + 3]; px[i] = Math.round(from[i] * a / 255); px[i + 1] = Math.round(from[i + 1] * a / 255); px[i + 2] = Math.round(from[i + 2] * a / 255); px[i + 3] = a; }
      out.push(new Uint32Array([PIXELS, 16 + px.length, id, w, h, w * h <= 65536 ? MIPMAPS : 0]), px);
      this.pixels = new Uint8ClampedArray(0);      // Godot has them now
      return;
    }
    const body = [];
    for (const r of this.pen.records) if (r.sheet && !r.sheet.sent) r.sheet.define(out);
    this.pen.write(body);
    out.push(new Uint32Array([DRAWING, 16 + body.reduce((n, part) => n + part.byteLength, 0), id, w, h, 0]), ...body);
  }
}

class Pen {
  constructor(sheet) {
    this.sheet = sheet;
    this.records = [];
    this.m = [1, 0, 0, 1, 0, 0];
    this.fillStyle = '#000000'; this.strokeStyle = '#000000';
    this.globalAlpha = 1; this.lineWidth = 1; this.lineCap = 'butt'; this.lineJoin = 'miter';
    this.imageSmoothingQuality = 'low';
    this.dash = [];
    this.mask = null;            // after `clip()`: the triangles of its area
    this.saved = [];
    this.path = [];
    const { width: w, height: h } = sheet;
    this.box = [-MARGIN, -MARGIN, w + MARGIN, h + MARGIN];
  }

  // ---------------------------------------------------------------- the state
  setTransform(a, b, c, d, e, f) { this.m = [a, b, c, d, e, f]; }
  scale(x, y) { const m = this.m; this.m = [m[0] * x, m[1] * x, m[2] * y, m[3] * y, m[4], m[5]]; }
  setLineDash(list) { this.dash = [...list]; }
  save() { this.saved.push({ m: this.m, fillStyle: this.fillStyle, strokeStyle: this.strokeStyle, globalAlpha: this.globalAlpha, lineWidth: this.lineWidth, lineCap: this.lineCap, lineJoin: this.lineJoin, dash: this.dash, mask: this.mask }); }
  restore() { Object.assign(this, this.saved.pop()); }
  /** px of a unit; the lines need the same scale in all directions. */
  get unit() {
    const [a, b, c, d] = this.m, s = Math.hypot(a, b);
    if (Math.abs(a * c + b * d) > 1e-6 * s * s || Math.abs(Math.hypot(c, d) - s) > 1e-6 * s) throw new Error('pen: a line needs the same scale in all directions');
    return s;
  }

  // ---------------------------------------------------------------- the path
  beginPath() { this.path = []; }
  moveTo(x, y) { const m = this.m; this.path.push({ p: [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]], closed: false, round: false }); }
  lineTo(x, y) {
    const sub = this.path.at(-1);
    if (!sub || sub.closed) return this.moveTo(x, y);
    const m = this.m;
    sub.p.push(m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]);
    sub.round = false;
  }
  closePath() { const sub = this.path.at(-1); if (sub) sub.closed = true; }
  rect(x, y, w, h) { this.moveTo(x, y); this.lineTo(x + w, y); this.lineTo(x + w, y + h); this.lineTo(x, y + h); this.closePath(); this.path.at(-1).round = true; }
  /** Only a whole circle. `round` = the ring has no dent, so it needs no libtess. */
  arc(x, y, r, from, to) {
    if (to - from < 2 * Math.PI) throw new Error('pen: only a whole circle');
    const n = Math.max(8, steps(r * this.unit, 2 * Math.PI)), sub = this.path.at(-1), fresh = !sub || sub.closed;
    if (!fresh && sub.p.length > 2) throw new Error('pen: a circle is a ring of its own');
    // after `moveTo`, the ring has its first point already. The ring has the area of the circle: a small one is not lighter.
    const wide = r * Math.sqrt(2 * Math.PI / n / Math.sin(2 * Math.PI / n));
    for (let i = fresh ? 0 : 1; i < n; i++) { const a = from + 2 * Math.PI * i / n, px = x + wide * Math.cos(a), py = y + wide * Math.sin(a); if (i === 0) this.moveTo(px, py); else this.lineTo(px, py); }
    this.path.at(-1).round = true;
  }

  // ---------------------------------------------------------------- what it draws
  /** The rings of the path in the box, and if they are `plain`: none has a dent, and all turn the same way. */
  rings() {
    const [x0, y0, x1, y1] = this.box, rings = [];
    let plain = true, turn = 0;
    for (const sub of this.path) {
      let p = thin(sub.p, true);
      if (p.length < 6) continue;
      let ax = Infinity, ay = Infinity, bx = -Infinity, by = -Infinity;
      for (let i = 0; i < p.length; i += 2) { ax = Math.min(ax, p[i]); bx = Math.max(bx, p[i]); ay = Math.min(ay, p[i + 1]); by = Math.max(by, p[i + 1]); }
      if (bx < x0 || ax > x1 || by < y0 || ay > y1) continue;
      if (ax < x0 || bx > x1 || ay < y0 || by > y1) p = cut(p, x0, y0, x1, y1);
      if (p.length < 6) continue;
      const side = Math.sign(area(p));
      plain &&= sub.round && (turn === 0 || side === turn);
      turn = side;
      rings.push(p);
    }
    return { rings, plain };
  }

  fill(rule = 'nonzero') {
    const { rings, plain } = this.rings();
    if (!rings.length) return;
    const style = this.fillStyle, opaque = typeof style === 'string' && colour(style)[3] * this.globalAlpha >= 1;
    // rings without a dent that all turn the same way: fans, if nobody sees that they overlap
    const mesh = plain && rule === 'nonzero' && (rings.length === 1 || opaque) ? fans(rings) : triangles(rings, rule);
    if (this.mask) throw new Error('pen: no fill in a clip');
    if (style instanceof Pattern) this.textured(mesh, style.sheet, compose(this.m, style.m), REPEAT);
    else if (typeof style === 'string') { const c = colour(style); c[3] *= this.globalAlpha; this.coloured(mesh, c); }
    else throw new Error('pen: this fill only for a whole canvas');
  }

  fillRect(x, y, w, h) {
    const style = this.fillStyle;
    if (style instanceof Gradient) {
      const [a, b, c, d, e, f] = this.m, sheet = this.sheet;
      if (a !== 1 || b || c || d !== 1 || e || f || x || y || w !== sheet.width || h !== sheet.height || this.records.length) throw new Error('pen: a gradient only on a whole empty canvas');
      sheet.pixels = new Uint8ClampedArray(w * h * 4);
      for (let k = 0, i = 0; k < h; k++) for (let j = 0; j < w; j++, i += 4) { const v = style.at(j + 0.5, k + 0.5); for (let n = 0; n < 4; n++) sheet.pixels[i + n] = v[n] * 255; }
      return;
    }
    const path = this.path;
    this.path = [];
    this.rect(x, y, w, h);
    this.fill();
    this.path = path;
  }

  clip() {
    if (this.mask) throw new Error('pen: no clip in a clip');
    this.mask = triangles(this.rings().rings);
  }

  stroke() {
    const parts = this.outline();
    if (!parts.length) return;
    const c = colour(this.strokeStyle), a = c[3] * this.globalAlpha;
    c[3] = a;
    const same = () => parts.map((p) => (area(p) < 0 ? turned(p) : p));      // all turn the same way: their areas add
    const [x0, y0, x1, y1] = this.box;
    if (this.mask) this.group(fans(parts), c, this.mask);
    else if (a >= 1) this.coloured(fans(parts), c);
    else if (parts.length <= JOINED) this.coloured(triangles(same()), c);
    else this.group(fans(parts), c, { points: [x0, y0, x1, y0, x1, y1, x0, y1], indices: [0, 1, 2, 0, 2, 3] });
  }

  /** The parts of the line of the path, each without a dent: the pieces, the round joints, the round ends. */
  outline() {
    const s = this.unit, half = this.lineWidth * s / 2, parts = [];
    if (!(half > 0)) return parts;
    if (this.lineJoin !== 'round' || !['round', 'butt'].includes(this.lineCap)) throw new Error('pen: only round joints, round or cut ends');
    const dash = (this.dash.length % 2 ? [...this.dash, ...this.dash] : this.dash).map((d) => d * s), [x0, y0, x1, y1] = this.box, pad = half + 2, round = this.lineCap === 'round';
    const out = (ax, ay, bx, by) => Math.max(ax, bx) < x0 - pad || Math.min(ax, bx) > x1 + pad || Math.max(ay, by) < y0 - pad || Math.min(ay, by) > y1 + pad;
    /** The part [t0, t1] of the segment from (ax, ay) by (dx, dy) that is in the box with its rim (Liang and Barsky); t0 >= t1 = none. */
    const inBox = (ax, ay, dx, dy) => {
      let t0 = 0, t1 = 1;
      for (const [q, lo, hi] of [[dx, x0 - pad - ax, x1 + pad - ax], [dy, y0 - pad - ay, y1 + pad - ay]]) {
        if (q === 0) { if (lo > 0 || hi < 0) return [1, 0]; continue; }
        const a = lo / q, b = hi / q;
        t0 = Math.max(t0, Math.min(a, b)); t1 = Math.min(t1, Math.max(a, b));
      }
      return [t0, t1];
    };
    /** A fan round (x, y) from the angle `from` by `turn`. */
    const fan = (x, y, from, turn) => {
      if (out(x, y, x, y)) return;
      const n = steps(half, turn), p = [x, y];
      for (let i = 0; i <= n; i++) { const a = from + turn * i / n; p.push(x + half * Math.cos(a), y + half * Math.sin(a)); }
      parts.push(p);
    };
    /** A piece of the line with its joints; `ends` = with round ends. */
    const line = (p, closed, ends) => {
      const n = p.length / 2;
      if (n < 2) return;
      const angle = (i) => Math.atan2(p[2 * i + 3] - p[2 * i + 1], p[2 * i + 2] - p[2 * i]);
      for (let i = 0; i + 1 < n; i++) {
        // only the part of the piece in the box: a long line far away gives nothing, and no number is large
        const [t0, t1] = inBox(p[2 * i], p[2 * i + 1], p[2 * i + 2] - p[2 * i], p[2 * i + 3] - p[2 * i + 1]);
        if (t0 >= t1) continue;
        const dx = p[2 * i + 2] - p[2 * i], dy = p[2 * i + 3] - p[2 * i + 1], ax = p[2 * i] + t0 * dx, ay = p[2 * i + 1] + t0 * dy, bx = p[2 * i] + t1 * dx, by = p[2 * i + 1] + t1 * dy;
        const d = Math.hypot(dx, dy), nx = -dy / d * half, ny = dx / d * half;
        parts.push([ax + nx, ay + ny, bx + nx, by + ny, bx - nx, by - ny, ax - nx, ay - ny]);
      }
      for (let i = closed ? 0 : 1; i + 1 < n; i++) {
        const before = angle(i === 0 ? n - 2 : i - 1), after = angle(i);
        let turn = after - before;
        turn -= 2 * Math.PI * Math.round(turn / (2 * Math.PI));
        if (Math.abs(turn) * half < 0.02) continue;
        // the open side of the corner: at a turn to the right hand (y goes down) the left side
        fan(p[2 * i], p[2 * i + 1], before + (turn > 0 ? -Math.PI / 2 : Math.PI / 2), turn);
      }
      if (ends && !closed) {
        fan(p[0], p[1], angle(0) + Math.PI / 2, Math.PI);
        fan(p[2 * n - 2], p[2 * n - 1], angle(n - 2) - Math.PI / 2, Math.PI);
      }
    };
    for (const sub of this.path) {
      const p = thin(sub.p, sub.closed);
      if (sub.closed && p.length >= 4) p.push(p[0], p[1]);
      if (!dash.length) { line(p, sub.closed && p.length >= 8, round); continue; }
      // the dashes: only inside the box, the pattern goes on outside
      const cycle = dash.reduce((a, b) => a + b, 0);
      if (!(cycle > 0)) continue;
      let at = 0, piece = null;       // the way along the line; the dash that is open
      const end = () => { if (piece && piece.length >= 4) line(piece, false, round); piece = null; };
      for (let i = 0; i + 2 < p.length; i += 2) {
        const ax = p[i], ay = p[i + 1], dx = p[i + 2] - ax, dy = p[i + 3] - ay, len = Math.hypot(dx, dy);
        const [t0, t1] = inBox(ax, ay, dx, dy);
        if (t0 >= t1) { end(); at += len; continue; }
        if (t0 > 0) end();
        let d = t0 * len;
        const last = t1 * len;
        while (d < last) {
          let phase = (at + d) % cycle, k = 0;
          while (k < dash.length - 1 && phase >= dash[k]) { phase -= dash[k]; k++; }
          const next = Math.min(last, d + Math.max(0, dash[k] - phase));
          if (k % 2) end();
          else {
            piece ??= [ax + dx * d / len, ay + dy * d / len];
            piece.push(ax + dx * next / len, ay + dy * next / len);
            if (next < last || t1 < 1) end();
          }
          d = next + (next < last ? 1e-9 : 0);
        }
        if (t1 < 1) end();
        at += len;
      }
      end();
    }
    return parts;
  }

  drawImage(sheet, x, y, w, h) {
    if (this.mask) throw new Error('pen: no picture in a clip');
    const m = this.m, at = (px, py) => [m[0] * px + m[2] * py + m[4], m[1] * px + m[3] * py + m[5]];
    const points = [...at(x, y), ...at(x + w, y), ...at(x + w, y + h), ...at(x, y + h)];
    this.textured({ points, indices: [0, 1, 2, 0, 2, 3] }, sheet, compose(m, [w / sheet.width, 0, 0, h / sheet.height, x, y]), 0);
  }

  createImageData(width, height) { return { width, height, data: new Uint8ClampedArray(width * height * 4) }; }
  putImageData(img, x, y) {
    if (x || y || img.width !== this.sheet.width || img.height !== this.sheet.height || this.records.length) throw new Error('pen: pixels only for a whole empty canvas');
    this.sheet.pixels = img.data;
  }
  createPattern(sheet, how) { if (how !== 'repeat') throw new Error('pen: only a pattern that repeats'); return new Pattern(sheet); }
  createLinearGradient(x0, y0, x1, y1) { return new Gradient(x0, y0, x1, y1); }

  // ---------------------------------------------------------------- the records
  /** A record that takes `n` more vertices: the last one, if it is of the same kind. */
  record(n, sheet, flags) {
    let r = this.records.at(-1);
    if (!r || r.group || r.sheet !== sheet || r.flags !== flags || r.points.length / 2 + n > MOST) this.records.push(r = { sheet, flags, points: [], colours: [], uvs: [], indices: [] });
    return r;
  }

  coloured({ points, indices }, c) {
    if (this.sheet.pixels) throw new Error('pen: a canvas has pixels or lines, not both');
    if (!indices.length) return;
    const r = this.record(points.length / 2, null, 0), first = r.points.length / 2;
    for (let i = 0; i < points.length; i += 2) { r.points.push(points[i], points[i + 1]); r.colours.push(c[0], c[1], c[2], c[3]); }
    for (const i of indices) r.indices.push(first + i);
  }
  /** `m` = from the pixels of `sheet` to the px of this canvas. */
  textured({ points, indices }, sheet, m, flags) {
    if (this.sheet.pixels) throw new Error('pen: a canvas has pixels or lines, not both');
    if (!indices.length) return;
    const det = m[0] * m[3] - m[1] * m[2], w = sheet.width, h = sheet.height, a = this.globalAlpha;
    // exactly a pixel of the picture on a px: no filter, the pixels stay as they are
    const whole = (v) => Math.abs(v - Math.round(v)) < 1e-6;
    if (Math.abs(m[0] - 1) < 1e-9 && Math.abs(m[3] - 1) < 1e-9 && Math.abs(m[1]) < 1e-9 && Math.abs(m[2]) < 1e-9 && whole(m[4]) && whole(m[5])) flags |= NEAREST;
    const inv = [m[3] / det / w, -m[1] / det / h, -m[2] / det / w, m[0] / det / h];
    // a pattern that repeats: the numbers stay small
    const u0 = flags & REPEAT ? Math.floor(-(inv[0] * m[4] + inv[2] * m[5])) : 0, v0 = flags & REPEAT ? Math.floor(-(inv[1] * m[4] + inv[3] * m[5])) : 0;
    const r = this.record(points.length / 2, sheet, flags), first = r.points.length / 2;
    for (let i = 0; i < points.length; i += 2) {
      const x = points[i] - m[4], y = points[i + 1] - m[5];
      r.points.push(points[i], points[i + 1]);
      r.colours.push(a, a, a, a);
      r.uvs.push(inv[0] * x + inv[2] * y - u0, inv[1] * x + inv[3] * y - v0);
    }
    for (const i of indices) r.indices.push(first + i);
  }

  /** A line of the colour `c` that shows only in the triangles of `mask`. */
  group({ points, indices }, c, mask) {
    if (!indices.length || !mask.indices.length) return;
    this.records.push({ group: true, points, indices, colour: c, mask });
  }

  write(out) {
    for (const r of this.records) {
      const nv = r.points.length / 2, ni = r.indices.length;
      if (r.group) {
        const mv = r.mask.points.length / 2, mi = r.mask.indices.length;
        out.push(new Uint32Array([GROUP, 32 + 8 * (mv + nv) + 4 * (mi + ni), mv, mi, nv, ni]), new Float32Array(r.colour), new Float32Array(r.mask.points), new Uint32Array(r.mask.indices), new Float32Array(r.points), new Uint32Array(r.indices));
        continue;
      }
      out.push(new Uint32Array([MESH, 16 + (r.sheet ? 32 : 24) * nv + 4 * ni, r.sheet ? r.sheet.id : 0, r.flags, nv, ni]), new Float32Array(r.points), new Float32Array(r.colours));
      if (r.sheet) out.push(new Float32Array(r.uvs));
      out.push(new Uint32Array(r.indices));
    }
  }
}

const turned = (p) => { const out = []; for (let i = p.length - 2; i >= 0; i -= 2) out.push(p[i], p[i + 1]); return out; };
/** `a` after `b`: from the units of b to the px of a. */
const compose = (a, b) => [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1], a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3], a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]];
/** Each ring as a fan from its first point. */
function fans(rings) {
  const points = [], indices = [];
  for (const p of rings) {
    const first = points.length / 2;
    for (const v of p) points.push(v);
    for (let i = 1; i + 1 < p.length / 2; i++) indices.push(first, first + i, first + i + 1);
  }
  return { points, indices };
}
