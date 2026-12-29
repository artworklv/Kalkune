// How strong the leaves of the doors are against the dead. The server has the same numbers in its list of the doors (tools/doors.mjs).
const ROOM = 4, FLAT = 5, STREET = 6, STEEL = 7;

/** A gate does not break: at the end its lock gives way and it opens. */
export const forced = (kind) => kind === 'garage' || kind === 'gate';

/** The blows that a leaf stands, 0 = the dead do not touch it (a lid). `kind` as in site.js. */
export function blowsOf(kind, steel) {
  if (forced(kind)) return STEEL;
  if (!['door', 'balcony', 'apt_door', 'entrance', 'basement', 'refuse'].includes(kind)) return 0;
  return steel ? STEEL : { door: ROOM, balcony: ROOM, apt_door: FLAT }[kind] ?? STREET;
}
