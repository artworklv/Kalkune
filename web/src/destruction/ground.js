// What the ground is made of: the kind of each ground material, how a blast digs it, and its colour. The
// craters (terrain.js) read it here; what a blast throws out is in game/destruction/debris.gd.

/** The kinds; the numbers are in the map of the shader too. */
export const SOIL = 0, ASPHALT = 1, SETT = 2, PAVER = 3, CONCRETE = 4, GRAVEL = 5, SAND = 6;
/** The site in game coordinates: [x0, z0, x1, z1]; the tiles of the territory begin outside it. */
export const SITE_RECT = [-240, -240, 304, 240];
/** A curb: it goes with the ground, but it is not the height of the ground. */
export const CURB = 100;

const NAMES = {
  [SOIL]: ['grass', 'dirt', 'soil', 'gar_dirt', 'park_floor', 'pond_mud', 'kv_soil', 'kv_track', 'town_grass', 'town_dirt', 'lake_soil', 'lake_bed', 'sands_turf',
    'dt_rd_dirt', 'dt_rd_mud', 'dt_rd_puddle', 'dt_rd_ploughed', 'dt_rd_stubble', 'dt_rd_winter'],
  [ASPHALT]: ['asphalt', 'kv_asphalt_old', 'kv_asphalt_lot', 'town_asphalt', 'dt_rd_asphalt', 'dt_rd_asphalt_old', 'dt_rd_tar'],
  [SETT]: ['dt_rd_sett'],
  [PAVER]: ['town_pavement', 'dt_rd_paver'],
  [CONCRETE]: ['dt_rd_concrete_slab'],
  [GRAVEL]: ['town_ballast', 'lake_gravel', 'sands_road', 'dt_rd_gravel'],
  [SAND]: ['kv_sand', 'lake_sand', 'sands_sand', 'sands_cliff'],
  [CURB]: ['town_curb', 'dt_rd_curb', 'curb'],
};
const OF = new Map();
for (const [kind, names] of Object.entries(NAMES)) for (const n of names) OF.set(`k16_${n}`, +kind);

/** The kind of the ground of a material (`CURB` for a curb), undefined for all that is not ground. */
export const groundOf = (materialName) => OF.get(materialName);

/**
 * `hard`: a cover that breaks with an edge (else the ground rises in a soft rim). `wide`, `deep`: the size of the bowl
 * against that in soil.
 */
export const GROUNDS = [
  { hard: false, wide: 1, deep: 1 },
  { hard: true, wide: 0.92, deep: 0.85 },
  { hard: true, wide: 0.95, deep: 0.8 },
  { hard: true, wide: 0.95, deep: 0.85 },
  { hard: true, wide: 0.78, deep: 0.62 },
  { hard: false, wide: 1.02, deep: 0.85 },
  { hard: false, wide: 1.12, deep: 0.9 },
];
/** The colour (linear) of what a blast throws over the ground of each kind: earth, or the crushed bed of the cover. */
export const TONES = [[0.062, 0.044, 0.031], [0.15, 0.137, 0.12], [0.27, 0.222, 0.16], [0.3, 0.262, 0.21], [0.36, 0.335, 0.3], [0.16, 0.145, 0.125], [0.3, 0.235, 0.15]];
/** A blast in a pit that is there: the cover is gone. */
export const PIT = 7;
