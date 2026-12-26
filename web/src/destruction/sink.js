// Triangles that grow: the liners, the rods and the pieces of the balconies. Corners come counterclockwise and go out
// clockwise (Godot). `both`: the two sides, so that the shader of the walls can draw a broken edge.
export class Sink {
  constructor(extra = 1, both = false) { this.both = both; this.pos = []; this.nor = []; this.uv = []; this.more = []; this.extra = extra; }
  get count() { return this.pos.length / 3; }
  /** `n` = one normal or three; `more` = the numbers of a corner for the shader: one array or three. */
  tri(a, b, c, n, ta, tb, tc, more) {
    this.side(a, b, c, n, ta, tb, tc, more);
    if (this.both) this.side(a, c, b, n.map((v) => (Array.isArray(v) ? v.map((w) => -w) : -v)), ta, tc, tb, more);
  }
  side(a, b, c, n, ta, tb, tc, more) {
    const each = Array.isArray(n[0]), own = Array.isArray(more?.[0]);
    for (const [k, p, t] of [[0, a, ta], [2, c, tc], [1, b, tb]]) {
      const m = each ? n[k] : n;
      this.pos.push(p[0], p[1], p[2]);
      this.nor.push(m[0], m[1], m[2]);
      this.uv.push(t[0], t[1]);
      if (more) this.more.push(...(own ? more[k] : more));
    }
  }
  append(s) {
    for (const k of ['pos', 'nor', 'uv', 'more']) for (const v of s[k]) this[k].push(v);
  }
  write(pack) {
    return { pos: pack.add(Float32Array.from(this.pos)), nor: pack.add(Float32Array.from(this.nor)), uv: pack.add(Float32Array.from(this.uv)), more: pack.add(Float32Array.from(this.more)), extra: this.extra };
  }
}
