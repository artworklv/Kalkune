#!/usr/bin/env bun
// The numbers of the old game for game/tests/test_lamps.gd and test_environment.gd: runs lights.js and `celestial` of
// autumn.js of the old checkout (argument 1 = its web/) with stubs for the renderer and writes game/tests/data/night.json.
import { join, resolve } from 'node:path';
const old = resolve(process.argv[2] ?? join(import.meta.dir, '../../kalkune-16-zombies/web'));
const context = new Proxy({}, { get: (_, k) => (k === 'canvas' ? {} : k === 'measureText' ? () => ({ width: 1 }) : (...a) => (String(k).startsWith('create') ? { addColorStop() {} } : k === 'getImageData' ? { data: new Uint8ClampedArray(4 * a[2] * a[3]) } : undefined)), set: () => true });
globalThis.document = { createElement: () => ({ getContext: () => context, width: 1, height: 1, style: {} }), createElementNS: () => ({ style: {}, getContext: () => context }) };
globalThis.__START_SIZE__ = new Proxy({}, { get: () => 1 });
globalThis.location = { search: '' };
globalThis.navigator ??= { language: 'en' };
globalThis.localStorage ??= { getItem: () => null, setItem() {} };
await import(join(old, 'test/glob.mjs'));
const THREE = await import(join(old, 'node_modules/three/build/three.module.js'));
const { setupLights } = await import(join(old, 'src/lights.js'));
const { createKvartal, mergeKvartal } = await import(join(old, 'src/kvartal.js'));
const meta = await Bun.file(join(old, 'public/k16_meta.json')).json();
mergeKvartal(meta, await Bun.file(join(old, 'public/kvartal.json')).json(), new THREE.Group());
meta.kv.places = createKvartal(meta.kv).parts;
let abs = 14.5;
const renderer = { capabilities: { isWebGL2: true, getMaxAnisotropy: () => 1, maxTextures: 16 }, shadowMap: {}, properties: { get: () => ({}) }, initTexture() {}, getContext: () => ({}), info: {} };
const light = new THREE.DirectionalLight(), camera = new THREE.PerspectiveCamera();
const autumn = { state: () => ({ abs, hour: abs % 24, day: 1, rain: 0, wet: 0, fog: 0, exposure: 1 }), sun: light, light: new THREE.Color(), patch() {} };
const scene = new THREE.Scene();
const L = setupLights({ renderer, scene, camera, meta, fpLayer: 2, autumn, shadows: { add() {} } });
const hours = [15.2, 17, 18.4, 20.3, 22.6, 24.4, 30.7, 31.9, 43.1, 46.5, 55.2, 68];
const lit = {};
for (const at of hours) {
  abs = at;
  L.setServer({ sw: [], lamps: [], panels: [], off: [], meters: [] });
  let bits = '';
  for (let i = 0; i < L.lamps.length; i += 4) bits += [0, 1, 2, 3].reduce((n, k) => n | (L.lamps[i + k]?.lit ? 1 << k : 0), 0).toString(16);
  lit[at] = bits;
}
const source = await Bun.file(join(old, 'src/autumn.js')).text(), from = source.indexOf('const LATITUDE'), to = source.indexOf('// Sky colours');
const celestial = new Function('rad', `${source.slice(from, to).replace('/** Direction', '/* Direction')}; return { celestial, SUN_DECL, MOON_DECL, MOON_LAG_H };`)(THREE.MathUtils.degToRad);
const sky = [];
for (let hour = 0; hour < 24; hour += 1.5) {
  const row = [hour];
  for (const [h, decl] of [[hour, celestial.SUN_DECL], [hour + celestial.MOON_LAG_H, celestial.MOON_DECL]]) {
    const v = new THREE.Vector3();
    celestial.celestial(h, decl, v);
    row.push(...v.toArray().map((n) => +n.toFixed(6)));
  }
  sky.push(row);
}
const { ram, blown, pressed, strength } = await import(join(old, 'src/treeFall.js'));
const rams = [];
for (const kind of [0, 1]) for (const v of [1, 4, 9, 16]) for (const D of [0.05, 0.1, 0.18, 0.4]) for (const a of [0, 12]) {
  const r = ram(kind, kind ? 13600 : 1100, v, D, a);
  rams.push([kind, kind ? 13600 : 1100, v, D, a, r.left === null ? -1 : +r.left.toFixed(5), r.a]);
}
const blasts = [];
for (const R of [2.5, 6, 12]) for (const dist of [0.5, 3, 8]) for (const D of [0.05, 0.2, 0.5]) blasts.push([R, dist, D, blown(R, dist, D)]);
const trees = { rams, blasts, pressed: [0, 10, 40].map((a) => [a, pressed(0, a), pressed(1, a)]), strength: [0.05, 0.2, 0.45].map((D) => [D, strength(D)]) };
await Bun.write(join(import.meta.dir, '../game/tests/data/night.json'), JSON.stringify({ count: L.lamps.length, lit, sky, trees }));
console.log(L.lamps.length, Object.entries(lit).map(([h, b]) => `${h}: ${[...b].reduce((n, c) => n + parseInt(c, 16).toString(2).replaceAll('0', '').length, 0)}`).join(', '));
