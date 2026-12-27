// The texts of the programs that the first picture needs, from the build (tools/programs.mjs). The driver makes them while the page
// loads and builds the world. Without this file, or with an old one, the programs come later: nothing else changes.
// A cache for programs in the browser has some MB, ours need more: a second visit is as the first one.

/** [[vertex, fragment], …] */
export async function recall() {
  try {
    const file = await fetch(new URL('programs.bin', document.baseURI));
    if (!file.ok) return [];
    const { texts, programs } = await new Response(file.body.pipeThrough(new DecompressionStream('gzip'))).json();
    return programs.map(([v, f]) => [texts[v], texts[f]]);
  } catch { return []; }
}

/** The file for `programs`: each text once. */
export async function pack(programs) {
  const number = new Map(), id = (t) => { if (!number.has(t)) number.set(t, number.size); return number.get(t); };
  const list = programs.map(([v, f]) => [id(v), id(f)]);
  return new Response(new Blob([JSON.stringify({ texts: [...number.keys()], programs: list })]).stream().pipeThrough(new CompressionStream('gzip'))).arrayBuffer();
}
