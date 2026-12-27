# Old asphalt, loose gravel, a house round a court

Date: 2026-12-28. Pull request: not open yet.

## What changes

- Worn asphalt has patches over patches, nets of cracks, long cracks and seams closed with tar. Nothing repeats. Gravel and earth roads have heaps of small stones, dry and damp patches, and they do not shine in the rain.
- The new tiles of the streets need this: without it their asphalt is olive green (the pictures in the middle).
- The court of the kindergarten (house 7398) is outside: it rains there, and the place has no room name. Before, the one rectangle of the house covered it.
- The three new materials of the quarter (`k16_kv_brick_rose`, `k16_kv_brick_redpaint`, `k16_kv_door_red`) have their weather and their sound of a hit.

## How

- `game/world/paving.gdshaderinc` is the code of the old game (`OLD_TAR`, `LOOSE` in `autumn.js`), with the same numbers. The blue of the vertex colour of `k16_dt_rd_tar` is the wear and no colour.
- A material has two more numbers in `weather_table.gd` (old asphalt, loose stones). They go into the free channels of the last row of `table`. Only the shader of the ground reads them: no new program, no new texture. Other ground pays for one comparison.
- The roads of the site (`site_roads.glb`) have the same material, so they have the same look.
- The worker sends `roofs` only for a house with `parts` (`web/src/territory/houses.js`). `House.holds` and the dry places count these rectangles; the environment has room for the 4 nearest.

## Checks

- Unit tests: the packed rectangles (`web/test/territory.test.mjs`), the court and the order of the roofs (`game/tests/test_territory.gd`). `tools/check.sh`: 86 and 4135 checks pass.
- The finished build of the streets in the web build: house 7398 has 6 roofs, its court is outside, rain falls there.
- 8 places in dry weather and in rain beside the old game.
- Frame time (median of 250 frames, ms, 1280 × 720, two runs; before / after):

| Place | dry | rain |
| --- | --- | --- |
| Asphalt street | 15.4, 16.2 / 15.2, 16.8 | 14.9, 15.1 / 15.3, 15.2 |
| Gravel street | 8.2, 8.0 / 8.2, 8.3 | 8.1, 8.1 / 8.3, 8.2 |
| Dirt street | 7.8, 7.8 / 7.9, 9.2 | 7.9, 7.9 / 8.0, 9.3 |
| Asphalt of the site | 9.3, 9.2 / 9.6, 10.5 | 9.0, 9.2 / 9.6, 10.2 |
| Only asphalt in the picture | 7.5, 7.5 / 8.4, 8.9 | 7.4, 7.5 / 8.4, 8.9 |

## Known limits

- Where asphalt fills the picture, a frame takes about 1 ms more.
- In rain the bare edge of a lawn beside a gravel road holds a longer strip of water than in the old game. It was so before this change.

## Pictures

Left the old game, in the middle this game before, right after. Above dry, below in rain.

![](img/2026-12-28-old-asphalt/asphalt.webp)

![](img/2026-12-28-old-asphalt/site-tar.webp)

![](img/2026-12-28-old-asphalt/gravel.webp)

![](img/2026-12-28-old-asphalt/dirt.webp)
