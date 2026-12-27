// The texts of the programs of the last visit. The driver makes them while the page loads the world, so a player who comes back does
// not wait for them. A cache of the browser for programs has a few MB, ours need much more, so it is empty again at each visit.
const NAME = 'k16-programs';

/** The number of this build: another one has other texts. */
async function build() {
  const { headers } = await fetch(new URL('index.pck', document.baseURI), { method: 'HEAD' });
  return `${headers.get('content-length')} ${headers.get('etag') ?? headers.get('last-modified') ?? ''}`;
}

/** The [vertex, fragment] texts of the last visit with the same build, else []. */
export async function recall() {
  try {
    const kept = await (await caches.open(NAME)).match(new URL('programs', document.baseURI));
    if (!kept || kept.headers.get('x-build') !== await build()) return [];
    const { texts, programs } = await new Response(kept.body.pipeThrough(new DecompressionStream('gzip'))).json();
    return programs.map(([v, f]) => [texts[v], texts[f]]);
  } catch { return []; }      // no storage (a private window): as at the first visit
}

export async function keep(programs) {
  try {
    const number = new Map(), id = (t) => { if (!number.has(t)) number.set(t, number.size); return number.get(t); };
    const list = programs.map(([v, f]) => [id(v), id(f)]);
    const file = new Blob([JSON.stringify({ texts: [...number.keys()], programs: list })]).stream().pipeThrough(new CompressionStream('gzip'));
    await (await caches.open(NAME)).put(new URL('programs', document.baseURI), new Response(await new Response(file).blob(), { headers: { 'x-build': await build() } }));
  } catch { /* the next visit is as the first one */ }
}
