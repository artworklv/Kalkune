// The curtains of the four houses (curtains.js of the old game; docs/original-agents.md, section 2e): the fabrics of the flats, the
// pleated panels and their numbers. A panel is vertices in its own frame (x from its fixed edge, y from its low edge, z into the
// room) with the number of the panel; game/lamps/curtain.gdshader makes it narrow when it is open.
//
// Number of a curtain = the number of the server: house 16, 18, 20, 14; in a house the order of the meta; a room window has 2
// (the tulle, then the drapes). State 0 = closed, 1 = open.
import jpeg from 'jpeg-js';
import { createPack } from './pack.js';

// A texture is `folds` folds wide and `height` m high (0 = the height of the panel). `fold` = the width of a fold of a closed panel
// (m), `amp` = half the depth of its folds, `deep` = the folds of an open panel are this much deeper, `z` = the distance of the cloth from
// the wall, `bundle` = the width of an open panel [part of its closed width, least, most], `first` = its first layer.
const FABRIC = {
  tulle: { folds: 4, height: 0.8, fold: 0.2, amp: 0.01, deep: 2.6, z: 0.075, bundle: [0, 0, 0], first: 0, count: 3, thin: true },
  drape: { folds: 4, height: 0.6, fold: 0.18, amp: 0.014, deep: 2.8, z: 0.125, bundle: [0.2, 0.17, 0.3], first: 0, count: 7, thin: false },
  kitchen: { folds: 8, height: 0, fold: 0.09, amp: 0.008, deep: 2.4, z: 0.066, bundle: [0.2, 0.1, 0.16], first: 3, count: 3, thin: true },
};
const FILES = ['drape_1.jpg', 'drape_2.jpg', 'drape_3.jpg', 'drape_4.jpg', 'drape_5.jpg', 'drape_6.jpg', 'drape_7.jpg', 'tulle_1.png', 'tulle_2.png', 'tulle_3.png', 'kitchen_1.png', 'kitchen_2.png', 'kitchen_3.png'];
const HARDWARE = 7;                      // the layer of the cornices and strings: white enamel (u < 0.5), brown wood
const DIFFERENT = 0.15;                  // part of the windows that are not in the usual state by day
const TULLE_SHOWS = 0.14;                // the open tulle is this much wider than the open drape in front of it (m)
const DRAPE_SHOWS = 0.13;                // an open drape covers this much of the opening (m)
const CLUSTER = 24;                      // m: the curtains of a square are one mesh

// stable random numbers from a text (FNV-1a) and from a seed (mulberry32)
function hash(text) {
  let h = 2166136261;
  for (let i = 0; i < text.length; i++) h = Math.imul(h ^ text.charCodeAt(i), 16777619);
  return h >>> 0;
}
const chance = (text) => hash(text) / 4294967296;
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), a | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}


/** The vertices of a pleated panel, as `panelGeometry` of the old game: the crest of a fold is at 1/4 of its width. */
function pleats(kind, width, height, side, layer, random) {
  const f = FABRIC[kind], n = Math.max(2, Math.round(width / f.fold)), seg = f.thin ? 2 : 4, start = f.thin ? 0.25 : 0;
  const widths = Array.from({ length: n }, () => 0.75 + 0.5 * random()), scale = width / widths.reduce((a, b) => a + b, 0), cols = seg * n + 1;
  const pos = [], nor = [], uv = [], idx = [], vTop = f.height ? 0 : 1, vLow = f.height ? -height / f.height : 0;
  let x = 0;
  for (let k = 0; k < cols; k++) {
    const fold = Math.min(n - 1, Math.floor(k / seg)), q = k - fold * seg;
    const w = (q === 0 && fold > 0 ? (widths[fold] + widths[fold - 1]) / 2 : widths[fold]) * scale;
    if (k > 0) x += widths[Math.min(n - 1, Math.floor((k - 1) / seg))] * scale / seg;
    const turn = 2 * Math.PI * (start + k / seg);
    for (let row = 0; row < 2; row++) {
      const amp = f.amp * (row ? 1.25 : 0.8), slope = f.thin ? 0 : side * amp * Math.cos(turn) * 2 * Math.PI / w, len = Math.hypot(slope, 1);
      pos.push(side * x, row ? 0 : height, amp * (1 + Math.sin(turn)));
      nor.push(-slope / len, 0, 1 / len);
      uv.push((start + k / seg) / f.folds, 1 - (row ? vLow : vTop));      // the first row of a picture is its top
    }
    if (k < cols - 1) { const a = k * 2; idx.push(a + 1, a + 2, a + 3, a + 1, a, a + 2); }
  }
  return { pos, nor, uv, idx, layer: f.first + layer };
}
/** A box of one colour of the hardware layer. */
function box(x0, x1, y0, y1, z0, z1, u) {
  const g = { pos: [], nor: [], uv: [], idx: [], layer: HARDWARE }, lo = [x0, y0, z0], hi = [x1, y1, z1];
  for (const n of [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]) {
    const a = n.findIndex((v) => v !== 0), b = (a + 1) % 3, c = (a + 2) % 3, v = g.pos.length / 3;
    for (let k = 0; k < 4; k++) {
      const p = [0, 0, 0];
      p[a] = n[a] > 0 ? hi[a] : lo[a];
      p[b] = k === 1 || k === 2 ? hi[b] : lo[b];
      p[c] = k >= 2 ? hi[c] : lo[c];
      g.pos.push(...p);
      g.nor.push(...n);
      g.uv.push(u, 0.5);
    }
    g.idx.push(v, v + 1, v + 2, v, v + 2, v + 3);
  }
  return g;
}

/** @param {object} meta k16_meta.json @param {(name: string) => Promise<ArrayBuffer>} read a file of curtains/ */
export async function buildCurtains(meta, read) {
  const pack = createPack();
  const houses = [['16', '16'], ['18', '18'], ['20', '16'], ['14', '14']].map(([key, plan], id) => ({ id, key, plan, x: 0, y: 0, z: 0, yaw: 0, ...(key === '20' ? { x: meta.k20.x, y: meta.k20.y, z: meta.k20.z, yaw: meta.k20.yaw } : {}) }));
  const counts = houses.map((h) => meta.houses[h.id].curtains ?? 0), first = counts.map((_, h) => counts.slice(0, h).reduce((a, b) => a + b, 0));
  function chooseFabrics(house, list) {
    const levels = { 16: meta.levels, 18: meta.k18.levels, 14: meta.k14.levels }[house.plan];
    const flats = new Map();
    for (const p of list) {
      if (flats.has(p.apt)) continue;
      flats.set(p.apt, { apt: p.apt, floor: +p.lvl.slice(1), rooms: levels[p.lvl].rooms.filter((r) => r.apt === p.apt), fabric: {}, wood: chance(`${house.key}/${p.apt}/wood`) < 0.45 });
    }
    const all = [...flats.values()].sort((a, b) => (a.apt < b.apt ? -1 : 1));
    const near = (a, b, pad) => a.rooms.some((r) => b.rooms.some((q) => r.X0 - pad < q.X1 && q.X0 - pad < r.X1 && r.Y0 - pad < q.Y1 && q.Y0 - pad < r.Y1));
    for (const kind of ['drape', 'tulle', 'kitchen']) {
      const n = FABRIC[kind].count;
      all.forEach((f, at) => {
        const taken = new Set();
        for (let j = 0; j < at; j++) {
          const g = all[j];
          if (g.floor === f.floor ? near(f, g, 0.4) : kind === 'drape' && Math.abs(g.floor - f.floor) === 1 && near(f, g, -1)) taken.add(g.fabric[kind]);
        }
        const random = rng(hash(`${house.key}/${f.apt}/${kind}`));
        const order = Array.from({ length: n }, (_, i) => [random(), i]).sort((a, b) => a[0] - b[0]).map((e) => e[1]);
        f.fabric[kind] = order.find((i) => !taken.has(i)) ?? order[0];
      });
    }
    return flats;
  }


  const curtains = [], panels = [], meshes = new Map();
  // the frame of a window: x along the wall (to the right for a person in the room), y up, z into the room
  const add = (thin, g, win, panel) => {
    const key = `${win.h}|${Math.floor(win.o[0] / CLUSTER)}|${Math.floor(win.o[2] / CLUSTER)}|${thin}`;
    if (!meshes.has(key)) meshes.set(key, { h: win.h, thin, pos: [], nor: [], uv: [], part: [], idx: [] });
    const m = meshes.get(key), v = m.pos.length / 3;
    for (const x of g.pos) m.pos.push(x);
    for (const x of g.nor) m.nor.push(x);
    for (const x of g.uv) m.uv.push(x);
    for (let i = 0; i < g.pos.length / 3; i++) m.part.push(panel, g.layer, 0);
    for (const i of g.idx) m.idx.push(i + v);
  };
  /** A panel: its fixed edge in the game axes, the direction along the wall and into the room, closed width, open width, depth of an open fold. */
  const place = (win, x, y, z, width, bundle, deep) => {
    panels.push({ o: [win.o[0] + win.d[0] * x + win.n[0] * z, win.o[1] + y, win.o[2] + win.d[1] * x + win.n[1] * z], d: win.d, n: win.n, s: bundle / width, deep });
    return panels.length - 1;
  };
  houses.forEach((house, h) => {
    const source = houses.findIndex((x) => x.plan === house.plan), list = meta.curtains.filter((p) => p.h === source), flats = chooseFabrics(house, list);
    const c = Math.cos(house.yaw), s = Math.sin(house.yaw), turn = ([x, z]) => [x * c + z * s, -x * s + z * c];
    list.forEach((p, n) => {
      const flat = flats.get(p.apt), key = `${house.key}/${n}`, [floor, sill, head, ceil] = p.y, at = turn([p.p[0], p.p[2]]);
      const win = { h, o: [house.x + at[0], house.y, house.z + at[1]], d: turn(p.d), n: turn(p.n) }, w = { o: win.o, d: win.d, n: win.n, c: p.c, w: p.w, y: p.y, room: p.room, apt: p.apt };
      const random = rng(hash(key)), differs = chance(`${key}/state`) < DIFFERENT, variant = Math.floor(chance(`${key}/variant`) * 3), number = first[h] + p.i;
      const curtain = (i, kind, def, y0, y1, z) => (curtains[i] = { h, kind, def, y0, y1, z, fabric: flat.fabric[kind], win: w, panels: [] });
      const panel = (q, x, side, width) => {
        const f = FABRIC[q.kind], pn = { x, side, width, bundle: Math.min(width, Math.max(f.bundle[1], Math.min(f.bundle[2], f.bundle[0] * width))) };
        pn.g = pleats(q.kind, width, q.y1 - q.y0, side, flat.fabric[q.kind], random);
        q.panels.push(pn);
        return pn;
      };
      const finish = (q) => {
        const f = FABRIC[q.kind];
        for (const pn of q.panels) { pn.i = place(win, pn.x, q.y0, f.z, pn.width, pn.bundle, f.deep); add(f.thin, pn.g, win, pn.i); delete pn.g; }
      };
      if (p.k === 'room') {
        const left = -p.c[0], right = p.c[1], top = Math.min(ceil - 0.045, head + 0.2);
        add(false, box(left, right, top, top + 0.03, 0.04, 0.17, flat.wood ? 0.75 : 0.25), win, place(win, 0, 0, 0, 1, 1, 1));
        // the tulle goes to one side: away from a loggia door, else to a random side
        const tulle = curtain(number, 'tulle', differs && variant > 0 ? 1 : 0, floor + 0.035, top, FABRIC.tulle.z + FABRIC.tulle.amp);
        const toLeft = p.door ? p.door[0] + p.door[1] > 0 : chance(`${key}/side`) < 0.5;
        const net = panel(tulle, toLeft ? left + 0.015 : right - 0.015, toLeft ? 1 : -1, right - left - 0.03);
        const drapes = curtain(number + 1, 'drape', differs && variant !== 1 ? 0 : 1, floor + 0.02, top, FABRIC.drape.z + FABRIC.drape.amp), mid = (left + right) / 2;
        const halves = [panel(drapes, left, 1, mid + 0.02 - left), panel(drapes, right, -1, right - mid + 0.02)];
        // an open drape reaches into the opening; the open tulle shows beside it: a player can aim at it
        halves.forEach((half, side) => { half.bundle = Math.min(half.width * 0.45, Math.max(half.bundle, p.c[side] - p.w / 2 + DRAPE_SHOWS)); });
        net.bundle = Math.min(net.width, halves[toLeft ? 0 : 1].bundle + TULLE_SHOWS);
        finish(tulle);
        finish(drapes);
      } else {
        // the kitchen: a string at the middle of the window, 2 short curtains below it
        const left = -Math.min(p.c[0], p.w / 2 + 0.07), right = Math.min(p.c[1], p.w / 2 + 0.07), top = sill + 0.7, z = FABRIC.kitchen.z + FABRIC.kitchen.amp;
        add(false, box(left - 0.01, right + 0.01, top - 0.012, top - 0.005, z - 0.004, z + 0.003, 0.25), win, place(win, 0, 0, 0, 1, 1, 1));
        const pair = curtain(number, 'kitchen', differs ? 1 : 0, sill - 0.06, top, z), mid = (left + right) / 2;
        panel(pair, left, 1, mid + 0.015 - left);
        panel(pair, right, -1, right - mid + 0.015);
        finish(pair);
      }
    });
  });
  const images = [];
  for (const name of FILES) {
    const file = new Uint8Array(await read(name));
    if (name.endsWith('png')) images.push({ type: 'image/png', run: pack.add(file) });
    else {      // Godot 4.7 does not read a JPEG with the standard Huffman tables
      const { width, height, data } = jpeg.decode(file, { useTArray: true });
      images.push({ type: 'rgba', width, height, run: pack.add(data) });
    }
  }
  return pack.finish({
    images, first, counts, panels, curtains,
    meshes: [...meshes.values()].map((m) => ({ h: m.h, thin: m.thin, pos: pack.add(Float32Array.from(m.pos)), nor: pack.add(Float32Array.from(m.nor)), uv: pack.add(Float32Array.from(m.uv)), part: pack.add(Float32Array.from(m.part)), idx: pack.add(Uint32Array.from(m.idx)) })),
  });
}
