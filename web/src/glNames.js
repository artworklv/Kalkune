/**
 * The next free name of a WebGL object, instead of `GL.getNewId` of the engine (tools/engine.mjs puts it into index.js). That one never
 * gives a name again, and it fills each table with null up to the new name: the fences of each frame made the tables of all kinds
 * longer for ever, about 10 MB a minute. `table[0]` is no name; a deleted object leaves null.
 */
export function newName(GL, table) {
  const n = Math.max(1, table.length);
  let i = table.next ?? 1;
  while (i < n && table[i]) i++;
  // at the end: from the start again, but only after as many new names as half of the table, so that a full table costs nothing
  table.given = (table.given ?? 0) + 1;
  if (i === n && table.given * 2 >= n) {
    table.given = 0;
    for (i = 1; i < n && table[i];) i++;
  }
  if (!table.length) table[0] = null;
  table[i] = null;
  table.next = i + 1;
  GL.counter = Math.max(GL.counter, i + 1);      // the engine takes a larger name of a program for a wrong one
  return i;
}
