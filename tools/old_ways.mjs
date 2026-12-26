#!/usr/bin/env bun
// old_ways.mjs <web of kalkune-16>: the ways of the old game (zombieNav.js with the collision tree of three.js) on the real site, as
// the fixture web/test/fixtures/ways.json for web/test/ways.test.mjs.
import { join, resolve } from 'node:path';
import { siteWorld } from '../web/test/siteWorld.mjs';

const old = resolve(process.argv[2]), root = join(import.meta.dir, '..');
const THREE = await import(join(old, 'node_modules/three/build/three.module.js'));
const { Capsule } = await import(join(old, 'node_modules/three/examples/jsm/math/Capsule.js'));
const { CubeOctree } = await import(join(old, 'src/octree.js'));
const { createNav } = await import(join(old, 'src/zombieNav.js'));
const { bodies, doors, samples } = await siteWorld(join(root, 'models'));

const tree = new CubeOctree();
for (const f of bodies) for (let i = 0; i < f.length; i += 9) {
  // the files of the port are clockwise
  const p = [0, 6, 3].map((o) => new THREE.Vector3(f[i + o], f[i + o + 1], f[i + o + 2]));
  tree.addTriangle(new THREE.Triangle(...p));
}
tree.calcBox();
tree.build();
const ray = new THREE.Ray(), hit = new THREE.Vector3(), cap = new Capsule(), D = new THREE.Vector3(), tris = [];
const distance = (x, y, z, dx, dy, dz, max) => {
  ray.origin.set(x, y, z); ray.direction.set(dx, dy, dz);
  tris.length = 0;
  tree.getRayTriangles(ray, tris);
  let best = max;
  for (const t of tris) if (ray.intersectTriangle(t.a, t.b, t.c, false, hit)) best = Math.min(best, hit.distanceTo(ray.origin));
  return best;
};
// the leaf as its middle plane: the box of the file holds the handles too
const leaves = doors.map((d) => {
  const thin = d.box[1][0] - d.box[0][0] < d.box[1][2] - d.box[0][2] ? 0 : 2, mid = (d.box[0][thin] + d.box[1][thin]) / 2;
  d.box[0][thin] = mid - 0.0005; d.box[1][thin] = mid + 0.0005;
  const m = new THREE.Mesh(new THREE.BoxGeometry(...[0, 1, 2].map((c) => d.box[1][c] - d.box[0][c])).translate(...[0, 1, 2].map((c) => (d.box[0][c] + d.box[1][c]) / 2)), new THREE.MeshBasicMaterial({ side: THREE.DoubleSide }));
  m.position.fromArray(d.at); m.quaternion.fromArray(d.quat); m.updateMatrixWorld(true);
  m.userData.id = d.id;
  return m;
});
const rc = new THREE.Raycaster();
const nav = createNav({
  floor: (x, y, z) => { const d = distance(x, y + 1, z, 0, -1, 0, 1.75); return d < 1.75 ? y + 1 - d : null; },
  stand(x, y, z, out) {
    for (let n = 0; n < 3; n++) {
      cap.radius = 0.27; cap.start.set(out[0], y + 0.7, out[1]); cap.end.set(out[0], y + 1.35, out[1]);
      const r = tree.capsuleIntersect(cap);
      if (!r || r.depth < 0.02) return true;
      if (n === 2 || r.depth > 0.24 || Math.abs(r.normal.y) > 0.6) return false;
      out[0] += r.normal.x * (r.depth + 0.01); out[1] += r.normal.z * (r.depth + 0.01);
    }
    return false;
  },
  open(a, b) {
    D.set(b.x - a.x, b.y - a.y, b.z - a.z);
    const len = D.length();
    return len < 0.01 || distance(a.x, a.y + 0.85, a.z, D.x / len, D.y / len, D.z / len, len) >= len - 1e-3;
  },
  door(a, b) {
    D.set(b.x - a.x, 0, b.z - a.z);
    const len = D.length();
    if (len < 0.01) return null;
    rc.set(new THREE.Vector3(a.x, a.y + 1, a.z), D.divideScalar(len));
    rc.far = len;
    return rc.intersectObjects(leaves.filter((l) => Math.hypot(l.position.x - a.x, l.position.z - a.z) < 3), false)[0]?.object.userData ?? null;
  },
  shut: () => true,
});

const out = [];
for (const { player, from } of samples) {
  nav.clear();
  while (nav.update(...player, 1e9), nav.stats().busy);
  const list = from.map((p) => {
    // the way as the old zombie walks it: point after point
    const at = {};
    let [x, y, z] = p, first = null, seen = [];
    for (let n = 0; n < 400; n++) {
      if (!nav.next(x, y, z, at)) return first === null ? null : { left: first, doors: seen, end: [x, y, z] };
      first ??= at.left;
      if (at.door && seen.at(-1) !== at.door.id) seen.push(at.door.id);
      if (at.left < 0.8) break;
      const d = Math.hypot(at.x - x, at.z - z) || 1, s = Math.min(d, 0.2);
      x += (at.x - x) / d * s; z += (at.z - z) / d * s; y = at.y;
    }
    return { left: first, doors: seen, end: [x, y, z] };
  });
  console.log(player, nav.stats(), list.map((w) => w && `${w.left.toFixed(1)}:${w.doors}`).join(' '));
  out.push(list.map((w) => w && { left: +w.left.toFixed(2), doors: w.doors, end: w.end.map((v) => +v.toFixed(2)) }));
}
await Bun.write(join(root, 'web/test/fixtures/ways.json'), JSON.stringify(out));
