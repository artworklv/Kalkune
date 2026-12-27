// The flights to the basements of house 14. In the model the foot of each flight ends in a closed corner: its rail goes on to the wall
// under the yard door, so nobody comes from the flight into the 58 rooms of the basement. Here a flight is 0.94 m shorter and
// steeper: at its foot there is a way of 0.8 m round the end of the rail.
import { IDENTITY, matrixOf, multiply, place } from './readFlat.js';

const FOOT = -1.06, NEW_FOOT = -2.0;      // x of the lowest step
const PARTS = /^k16_(concrete|terrazzo|whitewash|handrail|metal_dark)$/;

/** Changes the vertices of `file` (readFlat) in place. `k14` = the house in k16_meta.json. */
export function openBasements(file, k14) {
  const { doc } = file, top = k14.wells[0][0], { F1, B1 } = k14.floors, slope = (F1 - B1) / (FOOT - top), part = (NEW_FOOT - top) / (FOOT - top);
  let moved = 0;
  const visit = (i, up) => {
    const n = doc.nodes[i], m = multiply(up, matrixOf(n));
    if (n.mesh !== undefined) for (const p of doc.meshes[n.mesh].primitives) {
      if (!PARTS.test(doc.materials[p.material].name)) continue;
      const { pos } = file.primitive(p);
      for (let v = 0; v < pos.length; v += 3) {
        const [x, y, z] = place(m, pos[v], pos[v + 1], pos[v + 2]);
        if (x <= top || x > FOOT + 0.02 || y < B1 - 0.2) continue;
        // the steps, the slab under them and the rail over them; not the walls and the ceiling beside them
        const step = F1 - slope * (x - top);
        if (y > step + 1.2 || y > F1 + 1.2 || !k14.wells.some(([, z0, , z1]) => z > z0 - 0.002 && z < z1 + 0.005)) continue;
        pos[v] += (x - top) * (part - 1) / m[0];      // house 14 is not turned
        moved++;
      }
    }
    for (const c of n.children ?? []) visit(c, m);
  };
  for (const root of doc.scenes[doc.scene ?? 0].nodes) if (/^(solid|deco)__J\d_|^col__K14/.test(doc.nodes[root].name ?? '')) visit(root, IDENTITY);
  return moved;
}
