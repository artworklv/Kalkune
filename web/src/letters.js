// The engine draws the letters of a font into sheets, and for each new letter it sends the whole sheet again: 2 MB, up to 5 times in a frame. Such a
// package waits until the graphics process has room for it, and in a fight that was 50 to 100 ms (the first death, a new name, a new size).
// Here a sheet goes out by the rows that changed.
const LUMINANCE_ALPHA = 0x190A, UNSIGNED_BYTE = 0x1401;

/** The first and the last row of `now` that are not as in `old`, or null. `row` = the bytes of a row. */
export function changedRows(old, now, row) {
  let first = 0, last = now.length - 1;
  while (first <= last && old[first] === now[first]) first++;
  if (first > last) return null;
  while (old[last] === now[last]) last--;
  return [Math.floor(first / row), Math.floor(last / row)];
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
