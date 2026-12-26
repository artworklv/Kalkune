// The answer of a worker for game/core/pack.gd: [length of the JSON][JSON][binary runs]. `add` gives the run of a typed
// array, [first byte, bytes]; the JSON holds the runs.
export function createPack() {
  const parts = [];
  let size = 0;
  return {
    add(array) {
      const bytes = new Uint8Array(array.buffer, array.byteOffset, array.byteLength), run = [size, bytes.length];
      parts.push([size, bytes]);
      size = (size + bytes.length + 3) & ~3;
      return run;
    },
    finish(doc) {
      const json = new TextEncoder().encode(JSON.stringify(doc)), base = (4 + json.length + 3) & ~3;
      const out = new Uint8Array(base + size);
      new DataView(out.buffer).setUint32(0, json.length, true);
      out.set(json, 4);
      for (const [at, bytes] of parts) out.set(bytes, base + at);
      return out.buffer;
    },
  };
}
