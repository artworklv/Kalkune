// What the ground is made of (ground.js of the old game): the kind of each ground material. The craters read it.
const NAMES = [
  ['grass', 'dirt', 'soil', 'gar_dirt', 'park_floor', 'pond_mud', 'kv_soil', 'kv_track', 'town_grass', 'town_dirt', 'lake_soil', 'lake_bed', 'sands_turf',
    'dt_rd_dirt', 'dt_rd_mud', 'dt_rd_puddle', 'dt_rd_ploughed', 'dt_rd_stubble', 'dt_rd_winter'],
  ['asphalt', 'kv_asphalt_old', 'kv_asphalt_lot', 'town_asphalt', 'dt_rd_asphalt', 'dt_rd_asphalt_old', 'dt_rd_tar'],
  ['dt_rd_sett'],
  ['town_pavement', 'dt_rd_paver'],
  ['dt_rd_concrete_slab'],
  ['town_ballast', 'lake_gravel', 'sands_road', 'dt_rd_gravel'],
  ['kv_sand', 'lake_sand', 'sands_sand', 'sands_cliff'],
];
/** A curb goes with the ground, but it is not the height of the ground. */
export const CURB = 100;
const OF = new Map(['town_curb', 'dt_rd_curb', 'curb'].map((n) => [`k16_${n}`, CURB]));
NAMES.forEach((names, kind) => { for (const n of names) OF.set(`k16_${n}`, kind); });

/** 0 earth, 1 asphalt, 2 sett, 3 paver, 4 concrete, 5 gravel, 6 sand, 100 curb; −1 = not ground. */
export const groundOf = (material) => OF.get(material) ?? -1;
