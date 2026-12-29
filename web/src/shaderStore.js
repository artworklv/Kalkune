// The texts of the programs that the first picture needs, from the build (tools/programs.mjs). The driver makes them while the page
// loads and builds the world. Without this file, or with an old one, the programs come later: nothing else changes.
// A cache for programs in the browser has some MB, ours need more: a second visit is as the first one.

/** [[vertex, fragment, feedback], …] */
export async function recall() {
  try {
    const file = await fetch(new URL('programs.bin', document.baseURI));
    if (!file.ok) return [];
    return await unpack(file.body);
  } catch { return []; }
}

/** What `pack` made, from a stream. */
export async function unpack(stream) {
  const { lines, texts, programs } = await new Response(stream.pipeThrough(new DecompressionStream('gzip'))).json();
  const text = texts.map((parts) => {
    const out = [];
    for (let i = 0; i < parts.length; i += 2) for (let k = 0; k < parts[i + 1]; k++) out.push(lines[parts[i] + k]);
    return out.join('\n');
  });
  return programs.map(([v, f, ...feedback]) => [text[v], text[f], ...feedback]);
}

/** The text for a card whose uniform blocks have `most` bytes. The engine writes the size of its canvas lights by it: a Mac has 16 KB, the SwiftShader that makes the file 64. */
export const fit = (text, most) => (most < 65536 ? text.replace('#define MAX_LIGHTS 256\n', '#define MAX_LIGHTS 64\n') : text);

/** The file for `programs`: 40 MB of text with few different lines. Each line is there once; a text = [first line, how many, …]. */
export async function pack(programs) {
  const lines = [], number = new Map(), known = new Map(), texts = [];
  const id = (text) => {
    if (known.has(text)) return known.get(text);
    const parts = [];
    for (const line of text.split('\n')) {
      let n = number.get(line), last = parts.length - 2;
      // a run goes on when the next line of the list is the same text: most of a shader is as in the one before it
      if (last >= 0 && lines[parts[last] + parts[last + 1]] === line) { parts[last + 1]++; continue; }
      if (n === undefined) { number.set(line, n = lines.length); lines.push(line); if (last >= 0 && parts[last] + parts[last + 1] === n) { parts[last + 1]++; continue; } }
      parts.push(n, 1);
    }
    texts.push(parts);
    known.set(text, texts.length - 1);
    return texts.length - 1;
  };
  const list = programs.map(([v, f, ...feedback]) => [id(v), id(f), ...feedback]);
  return new Response(new Blob([JSON.stringify({ lines, texts, programs: list })]).stream().pipeThrough(new CompressionStream('gzip'))).arrayBuffer();
}
