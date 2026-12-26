// The materials of the tiles. One draw call holds many of them: the opaque ones share a shader, a vertex carries the
// number of its material (its place in OPAQUE), and a small texture has the numbers of each (parts.js, town.gd).
import { groundOf } from '../destruction/ground.js';

const list = (prefix, names) => names.split(' ').map((n) => prefix + n);
export const OPAQUE = [
  ...list('k16_town_', 'asphalt ballast barrier cabinet ceiling curb dirt door far fence fence_far frame grass lamp linoleum pavement plinth pole rail rail_top roof_felt roof_metal roof_slate sign sleeper wall_brick wall_panel wall_plaster wall_silicate wall_wood wallpaper'),
  ...list('k16_lake_', 'bed gravel paint roof sand soil solid'),
  ...list('k16_sands_', 'cliff concrete road sand turf'),
  ...list('k16_dt_ex_', 'boards_green boards_h boards_peel boards_v brick_old brick_red brick_silicate concrete log metal panel plaster plaster_worn plinth props roof_felt roof_metal roof_slate roof_tile trim'),
  ...list('k16_dt_in_', 'carpet carpet_wall concrete enamel fabric floor_lino floor_lino_brown floor_parquet floor_planks floor_tile metal misc paint plaster props tile wall_floral wall_herring wall_rhomb wall_stripe whitewash wood wood_dark'),
  ...list('k16_dt_rd_', 'asphalt asphalt_old concrete_slab curb dirt gravel mud paver ploughed puddle sett stubble tar winter'),
  ...list('k16_dt_st_', 'brick concrete hay lamp metal rust sign wire wood'),
  'k16_dt_blind', 'k16_dt_rubble',
];
const NUMBER = new Map(OPAQUE.map((n, i) => [n, i]));
export const numberOf = (name) => NUMBER.get(name) ?? -1;

const OWN = {
  k16_dt_decal: 'decal', k16_dt_st_film: 'film', k16_lake_film: 'lakefilm', k16_lake_mesh: 'veil', k16_dt_st_mesh: 'mesh', k16_dt_st_shrub: 'shrub',
  k16_town_window: 'window', k16_dt_glass: 'glass', k16_lake_wire: 'wire', k16_dt_st_wire: 'cable',
  k16_pond_water: 'river', k16_lake_water: 'lake', k16_flow_water: 'flow', k16_treeline: 'treeline', k16_town_shore: '',
};
/** The shader of a material: ground, town, inside, or one of its own; '' = it is not drawn. */
export function layerOf(name) {
  const own = OWN[name];
  if (own !== undefined) return own;
  if (numberOf(name) < 0) throw new Error(`the material ${name} is not in the list`);
  if (groundOf(name) !== undefined) return 'ground';
  return name === 'k16_dt_blind' || name.startsWith('k16_dt_in_') ? 'inside' : 'town';
}
