// Only the local preview contains these files. Each uses one original,
// unmodified binary library for interactions with the world.
export const sources = {
  sprinter: 'thin', jumper: 'thin', frog: 'thin', vomit: 'fat', gas: 'fat',
  sharkhead: 'thin', chainsawhead: 'avg', pinhead: 'brute', succubus: 'fem',
  incubus: 'avg', witch: 'fem',
};

// The binary header excludes tracks that the ordinary family never plays.
// Keep the two actions used by the new roles before baking the GPU rows.
const actions = { gas: ['Spit'], vomit: ['Spit'], incubus: ['Scream'] };

export function rigFiles(url) {
  const match = /specialists\/zombies_([a-z]+)\.glb$/.exec(url);
  if (!match) return { binary: url.replace(/zombies_(\w+)\.glb/, 'clips_$1.bin'), keep: [] };
  const id = match[1];
  if (!Object.hasOwn(sources, id)) throw Error('Unknown specialist ' + id);
  return { binary: url.slice(0, match.index) + 'clips_' + sources[id] + '.bin', keep: actions[id] ?? [] };
}
