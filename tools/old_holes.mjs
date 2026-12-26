#!/usr/bin/env bun
// What the old game cuts: old_holes.mjs <web/src of kalkune-16> writes web/test/fixtures/holes.json. Its destruction.js and
// terrain.js run here with their own code; only the page (canvas, textures, renderer) is empty.
import { existsSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { HOUSES, balconyHoles, bits, crateredPoints, cratersOf, holesOf, pointsOf } from '../web/test/holes.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), OLD = resolve(process.argv[2]);
if (!existsSync(join(OLD, 'destruction.js'))) throw new Error(`no destruction.js in ${OLD}`);
globalThis.__START_SIZE__ ??= {};
const blank = () => new Proxy(function () {}, { get: (_, k) => (k === Symbol.toPrimitive ? () => 0 : blank()), apply: () => blank(), set: () => true });
globalThis.document = { createElement: () => blank(), createElementNS: () => ({ addEventListener() {}, removeEventListener() {}, set src(v) {} }) };
const THREE = await import(join(OLD, '../node_modules/three/build/three.module.js'));
Bun.plugin({ name: 'page', setup(b) {
  b.onLoad({ filter: /src\/(i18n|autumn|rubble)\.js$/ }, ({ path }) => ({ loader: 'js', contents: path.endsWith('i18n.js') ? 'export const t = (k) => k;'
    : path.endsWith('rubble.js') ? 'export const createRubble = () => ({ update() {} });'
      : 'export const FX_LAYER = 1, SOFT = { k16Depth: { value: null }, k16Soft: { value: { x: 0 } } }, FOG = {};' }));
  b.onLoad({ filter: /src\/fx\.js$/ }, () => ({ loader: 'js', contents: "export const BOOK_GLSL = ''; export const volumesTexture = () => null;" }));
} });
const { setupDestruction } = await import(join(OLD, 'destruction.js'));
const { createHouses } = await import(join(OLD, 'houses.js'));
const { siteGrid } = await import(join(OLD, 'siteGrid.js'));
const { mergeKvartal, createKvartal } = await import(join(OLD, 'kvartal.js'));

// the triangles of the site, from the Pack of tools/models.mjs native
const file = await Bun.file(join(ROOT, 'build/site/models')).arrayBuffer(), size = new DataView(file).getUint32(0, true), base = (4 + size + 3) & ~3;
const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(file, 4, size))), cells = new Map(), key = (x, z) => Math.floor(x / 8) * 10000 + Math.floor(z / 8);
for (const c of doc.collision) {
  const f = new Float32Array(file, base + c.faces[0], c.faces[1] / 4), v = (i) => new THREE.Vector3(f[i], f[i + 1], f[i + 2]);
  for (let i = 0; i < f.length; i += 9) {
    const t = new THREE.Triangle(v(i), v(i + 6), v(i + 3)), at = new THREE.Box3().setFromPoints([t.a, t.b, t.c]);
    t.k16h = (c.house < 0 ? 0 : c.house) + (c.yard ? 8 : 0);
    if (c.ground !== null) t.k16g = c.ground;
    for (let x = Math.floor(at.min.x / 8); x <= Math.floor(at.max.x / 8); x++) for (let z = Math.floor(at.min.z / 8); z <= Math.floor(at.max.z / 8); z++) {
      const k = x * 10000 + z;
      if (!cells.has(k)) cells.set(k, []);
      cells.get(k).push(t);
    }
  }
}
const octree = {
  getRayTriangles(ray, out) { out.push(...cells.get(key(ray.origin.x, ray.origin.z)) ?? []); },
  getSphereTriangles(s, out) { const seen = new Set(); for (const x of [-1, 1]) for (const z of [-1, 1]) for (const t of cells.get(key(s.center.x + x * s.radius, s.center.z + z * s.radius)) ?? []) seen.add(t); out.push(...seen); },
};
const ground = doc.collision.filter((c) => c.ground !== null && c.house < 0).map((c) => ({ pos: new Float32Array(file, base + c.faces[0], c.faces[1] / 4), idx: Uint32Array.from({ length: c.faces[1] / 12 }, (_, i) => i) }));
const json = (n) => Bun.file(join(ROOT, 'models', n)).json();
async function world() {
  const meta = await json('k16_meta.json'), kv = await json('kvartal.json'), root = new THREE.Group();
  for (let i = 0; i < meta.extraPanes.length; i++) { const o = new THREE.Object3D(); o.name = `pane__extra${i}`; root.add(o); }
  mergeKvartal(meta, kv, root);
  meta.kv.places = createKvartal(meta.kv).parts;
  const houses = createHouses(meta, root);
  const D = setupDestruction({ renderer: { shadowMap: {} }, scene: new THREE.Scene(), camera: new THREE.PerspectiveCamera(), root, octree, meta, houses, audio: { play() {} }, physics: null, light: { patch() {} }, ambient: { value: null } });
  for (const H of D.houses) H.ready = true;
  D.terrain.addGrid(siteGrid(ground, [-240, -240, 304, 240]), true);
  D.terrain.loadTextures = () => {};
  return D;
}

const out = { houses: {}, balconies: [] };
const D = await world();
for (const [i, name] of HOUSES.entries()) {
  const H = D.houses[i], holes = holesOf(H.plan, i), points = pointsOf(H.plan, holes, i);
  for (const h of holes) H.addHole(...h);
  // a small face at each point, with the rule of the collision (`cutDepth`) and the distance of the field
  const cut = points.map(([x, y, z, ny]) => {
    const p = H.toGame(new THREE.Vector3(x, y, z)), t = { k16n: new THREE.Vector3(Math.sqrt(1 - ny * ny), ny, 0), k16m: [x, y, z], a: p, b: p, c: p }, depth = H.cutDepth(t);
    return H.sdfW(p.x, p.y, p.z) < depth;
  });
  out.houses[name] = { cut: bits(cut), count: cut.filter(Boolean).length, sdf: Buffer.from(Float32Array.from(points.slice(0, 500), (p) => H.sdf(p[0], p[1], p[2])).buffer).toString('base64') };
}
for (let seed = 0; seed < 12; seed++) {
  const W = await world(), H = W.houses[0], holes = balconyHoles(H.plan, seed);
  for (const h of holes) W.blast(h, 1, h[3]);
  out.balconies.push(H.balconies.filter((b) => b.broken).map((b) => b.i));
}
const C = await world(), list = cratersOf(), points = crateredPoints(list);
out.craters = list.map(([x, up, z, r]) => { const y = C.terrain.surfaceY(x, z) + up, ok = C.terrain.crater(x, y, z, r), c = C.terrain.craters.at(-1); return ok ? [y, c.size.A, c.size.D, c.size.kind] : [y]; });
out.surface = Buffer.from(Float32Array.from(points, ([x, z]) => C.terrain.surfaceY(x, z)).buffer).toString('base64');
out.dug = bits(points.map(([x, z]) => C.terrain.dugAt(x, z)));
await Bun.write(join(ROOT, 'web/test/fixtures/holes.json'), `${JSON.stringify(out)}\n`);
console.log(Object.fromEntries(Object.entries(out.houses).map(([k, v]) => [k, v.count])), out.balconies.map((b) => b.length).join(), out.craters.filter((c) => c.length > 1).map((c) => c[3]).join());
