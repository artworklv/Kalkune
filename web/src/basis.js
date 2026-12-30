// The pictures of the models (KTX2 of Basis Universal) in the format of the graphics card. The engine did this on the thread of the game: a picture
// of 2048 px stopped it for 100 ms, all of them for 3 s of each visit. Here a worker does it, with the same transcoder, and the game only gives the
// bytes to the card. vendor/basis is from three.js r188 (Apache 2.0).
import BASIS from '../vendor/basis/basis_transcoder.js';

let ready = null, formats = null;

/**
 * Before the first `picture`. `wanted` = of game/core/files.gd: { rgb, rgba }, each [the number of the format for Basis, for the engine] or null.
 * `get(file)` = its bytes. Without the transcoder the pictures stay KTX2, and the engine reads them.
 */
export async function prepare(wanted, get) {
  if (!wanted) return;
  ready ??= get('basis_transcoder.wasm').then((wasmBinary) => BASIS({ wasmBinary })).then((m) => { m.initializeBasis(); return m; }).catch((e) => { console.warn(`basis: ${e?.message ?? e}`); return null; });
  ready.module = await ready;
  formats = wanted;
}

/** A picture for a pack: { bytes, raw }. `raw` = [format of the engine, width, height, 1 = with mip levels], undefined = the bytes are the file as it was. */
export function picture(bytes) {
  const module = ready?.module;
  if (!module || !formats || bytes[0] !== 0xab || bytes[1] !== 0x4b) return { bytes };      // a PNG
  const file = new module.KTX2File(bytes);
  try {
    if (!file.isValid()) return { bytes };
    const width = file.getWidth(), height = file.getHeight(), levels = file.getLevels(), to = file.getHasAlpha() ? formats.rgba : formats.rgb;
    // the engine wants all mip levels or one
    if (!to || levels > 1 && levels !== 1 + Math.floor(Math.log2(Math.max(width, height))) || !file.startTranscoding()) return { bytes };
    const sizes = Array.from({ length: levels }, (_, l) => file.getImageTranscodedSizeInBytes(l, 0, 0, to[0])), out = new Uint8Array(sizes.reduce((a, b) => a + b, 0));
    let at = 0;
    for (const [l, size] of sizes.entries()) {
      if (!file.transcodeImage(out.subarray(at, at + size), l, 0, 0, to[0], 0, -1, -1)) return { bytes };
      at += size;
    }
    return { bytes: out, raw: [to[1], width, height, levels > 1 ? 1 : 0] };
  } finally {
    file.close();
    file.delete();
  }
}
