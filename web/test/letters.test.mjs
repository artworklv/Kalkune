import { expect, test } from 'bun:test';
import { install } from '../src/glState.js';
import { changedRows } from '../src/letters.js';

const KIND = 0x0DE1, LA = 0x190A, BYTE = 0x1401, W = 64, H = 32, ROW = 2 * W;

/** A card that keeps the pictures of its textures, as the one of a browser does. */
function card() {
  const sent = [];
  let bound = null;
  class GL {
    activeTexture() {}
    bindTexture(kind, t) { bound = t; }
    deleteTexture() {}
    getParameter() { return null; }
    getSupportedExtensions() { return []; }
    texImage2D(kind, level, inner, w, h, border, format, type, data, at = 0) {
      sent.push(['whole', data ? data.subarray(at, at + 2 * w * h).length : 0]);
      Object.assign(bound, { w, h, format, pixels: data ? data.slice(at, at + 2 * w * h) : new Uint8Array(2 * w * h) });
    }
    texSubImage2D(kind, level, x, y, w, h, format, type, data, at = 0) {
      sent.push(['rows', y, h]);
      bound.pixels.set(data.subarray(at, at + 2 * w * h), 2 * w * y);
    }
  }
  install(GL.prototype);
  return { gl: new GL(), sent };
}

const heap = new Uint8Array(3 * ROW * H), AT = 100;
const sheet = () => heap.slice(AT, AT + ROW * H);
const letter = (x, y, v) => { for (let r = y; r < y + 5; r++) heap.fill(v, AT + ROW * r + 2 * x, AT + ROW * r + 2 * x + 8); };

test('a sheet of letters goes out by the rows that changed, and the card has the same picture', () => {
  const { gl, sent } = card(), t = {};
  heap.fill(0);
  gl.bindTexture(KIND, t);
  const send = () => gl.texImage2D(KIND, 0, LA, W, H, 0, LA, BYTE, heap, AT);
  letter(3, 2, 200);
  send();
  expect(sent).toEqual([['whole', 0], ['rows', 2, 5]]);
  letter(20, 2, 90);
  letter(8, 20, 70);
  send();
  expect(sent.at(-1)).toEqual(['rows', 2, 23]);
  expect(t.pixels).toEqual(sheet());
  letter(20, 2, 0);      // a letter goes
  send();
  expect(sent.at(-1)).toEqual(['rows', 2, 5]);
  expect(t.pixels).toEqual(sheet());
  const n = sent.length;
  send();                // nothing changed
  expect(sent.length).toBe(n);
});

test('a larger sheet, another texture and a picture of another kind start new', () => {
  const { gl, sent } = card(), t = {}, other = {};
  heap.fill(0);
  letter(3, 2, 200);
  gl.bindTexture(KIND, t);
  gl.texImage2D(KIND, 0, LA, W, H / 2, 0, LA, BYTE, heap, AT);
  gl.texImage2D(KIND, 0, LA, W, H, 0, LA, BYTE, heap, AT);
  expect(t.h).toBe(H);
  expect(t.pixels).toEqual(sheet());
  gl.bindTexture(KIND, other);
  gl.texImage2D(KIND, 0, LA, W, H, 0, LA, BYTE, heap, AT);
  expect(other.pixels).toEqual(sheet());
  // somebody writes into it in another way: what we know is no longer true
  gl.texSubImage2D(KIND, 0, 0, 0, W, H, LA, BYTE, new Uint8Array(ROW * H).fill(7));
  gl.texImage2D(KIND, 0, LA, W, H, 0, LA, BYTE, heap, AT);
  expect(other.pixels).toEqual(sheet());
  gl.texImage2D(KIND, 0, 0x8058, W / 2, H, 0, 0x1908, BYTE, heap, AT);      // RGBA goes as it is
  expect(sent.at(-1)[0]).toBe('whole');
});

test('the rows that changed, wherever the picture lies in the memory', () => {
  for (const at of [0, 1, 4, 6]) {
    const a = new Uint8Array(48), memory = new Uint8Array(64), b = memory.subarray(at, at + 48);
    expect(changedRows(a, b, 12)).toBe(null);
    b[47] = 1;
    expect(changedRows(a, b, 12)).toEqual([3, 3]);
    b[13] = 1;
    expect(changedRows(a, b, 12)).toEqual([1, 3]);
    b[0] = 1;
    expect(changedRows(a, b, 12)).toEqual([0, 3]);
  }
});
