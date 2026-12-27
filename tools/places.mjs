// The places that speed.mjs and visits.mjs look at, and how each of the two games goes there.
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

// hour, place of the feet, yaw, pitch, the switch of a lamp that must be on
const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const TILES = (await Bun.file(join(ROOT, 'web/tiles.json')).json()).host;
export const PLACES = {
  'yard noon': [12, [24, -0.93, -9], Math.PI, 0], 'yard night': [21, [24, -0.93, -9], Math.PI, 0], 'flat night': [21, [0.7, 0.03, 5], 3.6, -0.05, 2],
  'stair night': [21, [8, 2.88, 4.2], 0, 0], 'park noon': [12, [44, -0.67, 36], 3.9, 0], 'pond noon': [12, [29.5, -1.37, -17], 0, 0],
  'street lamp Griva': [21, [-1993.5, -20, -1019], 0.785, 0.25],
};
export const NEW = {
  url: (port) => `http://127.0.0.1:${port}/?debug&server=ws://127.0.0.1:9`,
  ready: (p) => p.log.some(([, text]) => /site: ready/.test(text)),
  /** Draw calls and triangles of the last frame. */
  load: async (p) => [await p.eval(`k16('RenderingServer.get_rendering_info(2)')`), await p.eval(`k16('RenderingServer.get_rendering_info(1)')`)].map(Number),
  async go(p, [hour, at, yaw, pitch, lamp]) {
    const run = (c) => p.eval(`k16(${JSON.stringify(c)})`);
    await run(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
    await run(`player.place(Vector3(${at}),${yaw})`);
    await run(`player.set("pitch",${pitch})`);
    if (lamp !== undefined && await run(`module("lamps").units[${lamp}].on`) !== 'true') await run(`module("lamps").use_switch(${lamp})`);
  },
};
export const OLD = {
  url: (port) => `http://127.0.0.1:${port}/?debug&server=ws://127.0.0.1:9&town=${TILES}`,
  /** The player can play; some programs of far things come later. */
  open: (p) => p.eval('!!window.k16'),
  ready: (p) => p.eval('!!window.k16 && k16.shaders().pending === 0'),
  async go(p, [hour, at, yaw, pitch, lamp]) {
    await p.eval(`k16.env.setEnv({hour:${hour},rate:0,weather:0},true);k16.place(${at},${yaw});k16.look(${yaw},${pitch});${lamp === undefined ? '' : `if(!k16.lights.units[${lamp}].on)k16.lights.toggle(${lamp});`}0`);
  },
};
