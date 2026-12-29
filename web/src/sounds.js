// The sounds of the game: 420 small files at the start and 229 for the siege. The build puts them into some packs
// (tools/sounds.mjs): 650 requests at one time brought answers 503. packs.json = { packs: [file, …], files: { name: [pack, first byte, bytes] } }.
// A pack goes when each of its sounds was taken.
export function createSounds({ dir, get }) {
  const packs = new Map();
  let list = null;
  /** `again` = the caller is not the last one who reads it (the first page): its pack stays. */
  return async function read(name, again = false) {
    list ??= get(`${dir}/packs.json`).then((b) => JSON.parse(new TextDecoder().decode(b))).catch((e) => { list = null; throw e; });
    const { packs: files, files: where } = await list, at = where[name];
    if (!at) throw new Error(`${name}: not in the packs`);
    const [n, from, size] = at;
    if (!packs.has(n)) packs.set(n, { bytes: get(`${dir}/${files[n]}`), left: new Set(Object.keys(where).filter((k) => where[k][0] === n)) });
    const pack = packs.get(n);
    try {
      const out = (await pack.bytes).slice(from, from + size);
      if (!again) pack.left.delete(name);
      if (!pack.left.size) packs.delete(n);
      return out;
    } catch (e) {
      packs.delete(n);
      throw e;
    }
  };
}
