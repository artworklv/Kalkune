// "Is the world in the picture?" for the tools that measure: a run without a world is fast and its numbers say nothing (it happened).
// Three checks: the driver refused no draw call, the frame has the draw calls and triangles of the place, and the picture is as the
// stored one of the place in 32 x 18 fields (tools/pictures.json; `speed.mjs --keep-pictures` writes it: LOOK at the pictures first).
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const FILE = join(dirname(fileURLToPath(import.meta.url)), 'pictures.json'), stored = await Bun.file(FILE).exists() ? await Bun.file(FILE).json() : {};
// mean difference of a colour channel: another build 0.4-2, no world 14-95; the street lamp by night is nearly black: 3.7 without a world
const LIMIT = 4, LIMITS = { 'street lamp Griva': 1.5 }, RANGE = 0.35;

/** The page now (or the picture `shot` in base64), as 32 x 18 colours. */
export async function fields(page, shot = null) {
  const data = shot ?? (await page.send('Page.captureScreenshot', { format: 'png' })).data;
  return page.eval(`(async () => { const b = await createImageBitmap(await (await fetch('data:image/*;base64,${data}')).blob()), c = new OffscreenCanvas(32, 18), g = c.getContext('2d');
    const all = new OffscreenCanvas(b.width, b.height), h = all.getContext('2d'); h.drawImage(b, 0, 0); const d = h.getImageData(0, 0, b.width, b.height).data, out = [], w = b.width / 32, t = b.height / 18;
    for (let y = 0; y < 18; y++) for (let x = 0; x < 32; x++) { const s = [0, 0, 0]; let n = 0;
      for (let j = Math.floor(y * t); j < (y + 1) * t; j += 2) for (let i = Math.floor(x * w); i < (x + 1) * w; i += 2) { const k = (j * b.width + i) * 4; s[0] += d[k]; s[1] += d[k + 1]; s[2] += d[k + 2]; n++; }
      out.push(...s.map((v) => Math.round(v / n))); }
    return out; })()`);
}
export const apart = (a, b) => a.reduce((sum, v, i) => sum + Math.abs(v - b[i]), 0) / a.length;

/** The errors of WebGL in the log of the page: the driver refused a call. */
export const refused = (page) => page.log.filter(([, text]) => /WebGL.*(INVALID|too many errors)|GL_INVALID/.test(text));

/** Throws when the world is not in the picture. `game` = new | old; `load` = [draw calls, triangles] of the frame, where a game tells them. */
export async function check(page, game, place, { load = null, keep = false } = {}) {
  const bad = refused(page), now = await fields(page), name = `${game} ${place}`;
  if (bad.length) throw new Error(`${name}: NO NUMBER, the driver refused ${bad.length} draw calls: ${bad[0][1].slice(0, 160)}`);
  if (keep) {
    stored[name] = { load, fields: now.map((v) => v.toString(16).padStart(2, '0')).join('') };
    await Bun.write(FILE, `${JSON.stringify(stored, null, 1)}\n`);
    return 0;
  }
  const was = stored[name];
  if (!was) throw new Error(`${name}: no stored picture; look at the place, then speed.mjs --keep-pictures`);
  if (load) load.forEach((n, i) => { if (Math.abs(n / was.load[i] - 1) > RANGE) throw new Error(`${name}: NO NUMBER, ${n} ${['draw calls', 'triangles'][i]}, the scene has ${was.load[i]}`); });
  const d = apart(now, was.fields.match(/../g).map((x) => parseInt(x, 16)));
  if (d > (LIMITS[place] ?? LIMIT)) throw new Error(`${name}: NO NUMBER, the picture is not the one of the place (${d.toFixed(1)} apart)`);
  return d;
}
