// The engine draws the letters of a font into sheets, and for each new letter it sends the whole sheet again: 2 MB, up to 5 times in a frame. Such a
// package waits until the graphics process has room for it, and in a fight that was 50 to 100 ms (the first death, a new name, a new size).
// Here a sheet goes out by the rows that changed.
const LUMINANCE_ALPHA = 0x190A, UNSIGNED_BYTE = 0x1401;

/** The first and the last row of `now` that are not as in `old`, or null. `row` = the bytes of a row, a whole number of 4. */
export function changedRows(old, now, row) {
  // 4 bytes at a time: a sheet has 2 million, and a sentence sends it 20 times. `old` starts at 0; `now` is somewhere in the memory of the engine
  const wide = now.byteOffset % 4 === 0 && old.byteOffset % 4 === 0 && now.length % 4 === 0, n = wide ? now.length / 4 : now.length, size = wide ? row / 4 : row;
  const a = wide ? new Uint32Array(old.buffer, old.byteOffset, n) : old, b = wide ? new Uint32Array(now.buffer, now.byteOffset, n) : now;
  let first = 0, last = n - 1;
  while (first < n && a[first] === b[first]) first++;
  if (first === n) return null;
  while (a[last] === b[last]) last--;
  return [Math.floor(first / size), Math.floor(last / size)];
}

/** `gl` = the functions of the browser. The answer is a function for `texImage2D`: true = it sent the sheet `texture` itself. */
export function createLetters(gl) {
  const sheets = new WeakMap();
  return {
    forget(texture) { if (texture) sheets.delete(texture); },
    send(c, texture, kind, level, inner, w, h, border, format, type, data, at = 0) {
      if (!texture) return false;
      if (format !== LUMINANCE_ALPHA || type !== UNSIGNED_BYTE || level || border || !(data instanceof Uint8Array)) { sheets.delete(texture); return false; }
      const row = 2 * w, now = data.subarray(at, at + row * h);
      let old = sheets.get(texture);
      if (old?.w !== w || old.h !== h) {      // a new sheet: empty, and that needs no package
        gl.texImage2D.call(c, kind, 0, inner, w, h, 0, format, type, null);
        sheets.set(texture, old = { w, h, copy: new Uint8Array(row * h) });
      }
      const rows = changedRows(old.copy, now, row);
      if (!rows) return true;
      const [first, last] = rows;
      gl.texSubImage2D.call(c, kind, 0, 0, first, w, last - first + 1, format, type, data, at + row * first);
      old.copy.set(now.subarray(row * first, row * (last + 1)), row * first);
      return true;
    },
  };
}
