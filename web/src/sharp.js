// The pictures of a model whose largest levels are in a file of their own (tools/later.mjs): the first picture of the game does not wait for them.
import { read, write } from 'ktx-parse';
import { picture } from './basis.js';
import { createPack } from './pack.js';

/** `glb` = the model with pictures of half the size, `tops` = their largest levels. @returns a Pack: `images` = [{ image, type, run }], whole */
export function sharp(glb, tops) {
  const size = new DataView(glb).getUint32(12, true), doc = JSON.parse(new TextDecoder().decode(new Uint8Array(glb, 20, size))), bin = 28 + size;
  const head = new DataView(tops).getUint32(0, true), rows = JSON.parse(new TextDecoder().decode(new Uint8Array(tops, 4, head))), pack = createPack(), images = [];
  let at = 4 + head;
  for (const [image, bytes, unpacked, row] of rows) {
    const { byteOffset = 0, byteLength } = doc.bufferViews[doc.images[image].bufferView], c = read(new Uint8Array(glb, bin + byteOffset, byteLength));
    c.levels.unshift({ levelData: new Uint8Array(tops, at, bytes), uncompressedByteLength: unpacked });
    c.levelCount = c.levels.length;
    c.pixelWidth *= 2;
    c.pixelHeight *= 2;
    if (c.globalData) c.globalData.imageDescs = [row, ...c.globalData.imageDescs];
    const { bytes: ready, raw } = picture(write(c, { keepWriter: true }));
    images.push({ image, type: 'image/ktx2', run: pack.add(ready), raw });
    at += bytes;
  }
  return pack.finish({ images });
}
