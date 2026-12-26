#!/usr/bin/env bun
// Writes game/tests/data/places.json: the place texts, the levels and the plan of a house at sample points, by the functions
// of the old game. bun --preload <old web>/test/glob.mjs tools/places_fixture.mjs <old web>
import { readFileSync, writeFileSync } from 'node:fs';
const OLD = process.argv[2], SRC = `${OLD}/src`;
globalThis.localStorage ??= { getItem: () => null, setItem() {}, removeItem() {} };
globalThis.document ??= { documentElement: {}, querySelectorAll: () => [] };
const { t, setLang } = await import(`${SRC}/i18n.js`);
const { named, nameKey } = await import(`${SRC}/names.js`);
const { createKvartal } = await import(`${SRC}/kvartal.js`);
const { house20, BOX16 } = await import(`${SRC}/house20.js`);
const json = (n) => JSON.parse(readFileSync(`${OLD}/public/${n}`, 'utf8'));
const text = (n) => readFileSync(`${SRC}/${n}`, 'utf8');
const cut = (s, a, b) => { const i = s.indexOf(a), j = s.indexOf(b, i); if (i < 0 || j < 0) throw new Error(a); return s.slice(i, j); };
const meta = json('k16_meta.json'), M = json('town_meta.json'), kvartal = createKvartal(json('kvartal.json'));
const k20 = house20(meta.k20), wt = house20(meta.wt);

const main = text('main.js'), town = text('town.js'), garages = text('garages.js'), pond = text('pond.js');
const site = new Function('meta', 'k20', 'wtFrame', 't', 'named', 'nameKey', 'BOX16', `
  const levelName = ${/const levelName = ([^;]+);/.exec(main)[1]};
  ${cut(main, 'function levelAt(feet)', 'const clockEl')}
  ${cut(main, 'function houseAt(x, z, feet)', '// Key M in a building')}
  wt = wtFrame;
  const all = [...meta.k18.boxes, ...meta.k18.loggias], box = (l) => [Math.min(...l.map((b) => b[0])), Math.min(...l.map((b) => b[1])), Math.max(...l.map((b) => b[2])), Math.max(...l.map((b) => b[3]))];
  bounds18 = box(all); bounds14 = box(meta.k14.boxes);
  return { levelAt, levelAt18, levelAt14, locK18, locK14, locK22, locWT, locK16, houseAt, inRect, inPoly, YARD20, spot };`)(meta, k20, wt, t, named, nameKey, BOX16);
const loc = new Function('M', 't', 'named', `
  const T = M.tiles, SITE = M.site, detail = null, tiles = new Map(), rectDist = null, rectOf = null, collision = { solidAt: () => false };
  const built = new Set(T.built.map(([i, j]) => i + ',' + j)), replaced = new Set();
  ${cut(town, 'const inSite =', '\n')}
  ${cut(town, 'const waters = M.water', '\n  return {')}
  ${cut(town, 'function nearHouse', '\n}\n\n/** The waters of a tile')}
  return function ${cut(town, 'loc(x, z, feet) {', '/** The address of the placeholder')}`.replace(/,\s*$/, ''))(M, t, named);
const gates = meta.gar.gates.map((g) => { const [a, b, , d] = g.q, ux = b[0] - a[0], uz = b[1] - a[1], wx = d[0] - a[0], wz = d[1] - a[1]; return { num: g.num, a, ux, uz, wx, wz, uu: ux * ux + uz * uz, ww: wx * wx + wz * wz, y: g.y }; });
const gar = new Function('boxes', 'meta', 't', `${cut(garages, '  function at(x, y, z)', '  // the collider of a leaf')}${cut(garages, '  function loc(x, z, feet)', '  return {\n    boxes')} return loc;`)(gates, meta, t);
const pondLoc = new Function('P', 't', `const poly = P.poly, [bx0, bz0, bx1, bz1] = P.box; ${cut(pond, '  const inPoly = (x, z)', '  const smooth')} return function ${cut(pond, 'where(x, z, feet) {', '    depth,').trim().replace(/,$/, '')}`)(meta.pond, t);

/** `updateHud` of main.js without the ladder and the house ahead. */
function where(x, z, feet) {
  const [x20, z20] = k20.local(x, z);
  let html = gar(x, z, feet) ?? kvartal.loc(x, z, feet) ?? site.locWT(x, z, feet) ?? site.locK22(x, z, feet) ?? site.locK18(x, z, feet) ?? site.locK14(x, z, feet);
  if (html === null && site.inRect(site.YARD20, x20, z20)) html = site.locK16(x20, z20, feet - k20.y, site.spot('house', { n: 20 }), k20.name);
  if (html === null) html = loc(x, z, feet);
  if (html === null && x < -48) html = '<b>Randene</b> · Kalkūnes pagasts';
  return html ?? (x > 70 ? `<b>${site.spot('yard')}</b> · ${meta.k18.name}, Kalkūni` : pondLoc(x, z, feet)
    ?? (site.inPoly(meta.park.poly, x, z) ? `<b>${site.spot('yard')}</b> · Kalkūnes iela 16, Kalkūni · ${site.spot('park')}` : null)
    ?? site.locK16(x, z, feet, '', 'Kalkūnes iela 16'));
}

let seed = 16;
const rnd = () => { seed = (seed + 0x6d2b79f5) | 0; let v = Math.imul(seed ^ (seed >>> 15), 1 | seed); v = (v + Math.imul(v ^ (v >>> 7), 61 | v)) ^ v; return ((v ^ (v >>> 14)) >>> 0) / 4294967296; };
const between = (a, b) => +(a + (b - a) * rnd()).toFixed(3);
const inBox = ([x0, z0, x1, z1]) => [between(x0 - 3, x1 + 3), between(z0 - 3, z1 + 3)];
const any = (list) => list[Math.floor(rnd() * list.length)];
const points = [];
const add = (n, at, lo, hi) => { for (let i = 0; i < n; i++) points.push([...at().map((v) => +v.toFixed(3)), between(lo, hi)]); };
add(34, () => inBox([0, 0, 64, 9.8]), -2.9, 15.6);
add(24, () => k20.world(...inBox([0, 0, 64, 9.8])), -1.9, 16);
add(30, () => inBox(any([...meta.k18.boxes, ...meta.k18.loggias])), -1.7, 10.8);
add(30, () => inBox(any([...meta.k14.boxes, ...meta.k14.loggias, ...meta.k14.niches])), -3.5, 14.4);
add(20, () => inBox(any(meta.k22.boxes)), -3.3, 15.2);
add(16, () => wt.world(between(-6, 10), between(-7, 7)), 0, 32);
add(26, () => { const p = any(kvartal.parts.filter((k) => k.rects.length)); return p.frame.world(...inBox(any(p.rects).slice(0, 4))); }, -8, 6);
add(14, () => { const [a, , c] = any(meta.gar.gates).q; return [between(a[0], c[0]), between(a[1], c[1])]; }, -3.2, -2);
add(10, () => inBox(meta.pond.box), -3, -1);
add(20, () => [between(-230, 300), between(-230, 235)], -4, 0);
add(50, () => { const h = any(M.houses.filter((o) => !o.gone)); return [h.c[0] + between(-30, 30), h.c[1] + between(-30, 30)]; }, -5, 5);
add(16, () => any(M.water.map((w) => { const r = any(w.rings), i = 2 * Math.floor(rnd() * r.length / 2); return [r[i] / 10 + between(-4, 4), r[i + 1] / 10 + between(-4, 4)]; })), -20, 0);
add(10, () => [between(-4300, 3000), between(-2300, 3200)], -20, 10);
const rows = points.map(([x, z, feet]) => {
  const texts = {};
  for (const l of ['en', 'lv', 'ru']) { setLang(l); texts[l] = where(x, z, feet).replaceAll('<b>', '[b]').replaceAll('</b>', '[/b]'); }
  return { x, z, feet, texts, house: site.houseAt(x, z, feet) ?? '', levels: [site.levelAt(feet), site.levelAt18(feet), site.levelAt14(x, z, feet)] };
});
writeFileSync(new URL('../game/tests/data/places.json', import.meta.url), `[\n${rows.map((r) => ` ${JSON.stringify(r)}`).join(',\n')}\n]\n`);
console.log(rows.length, new Set(rows.map((r) => r.texts.en)).size, 'different texts');
