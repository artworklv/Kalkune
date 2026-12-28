# The list of the 29 sectors

Date: 2026-12-28. Issue: [#105](https://github.com/edgarMeinart/Kalkune/issues/105), part of [#92](https://github.com/edgarMeinart/Kalkune/issues/92). Pull request: [#168](https://github.com/edgarMeinart/Kalkune/pull/168).

## What changes

Nothing changes in the game yet. `data/sectors.json` is the list that the next tasks of the war read. It has 29 sectors, 60 links (49 with a road), 76 breach places and 608 spots where the dead can climb out.

![The sectors, their links and strongpoints](img/2026-12-28-sector-list/map.webp)

The colour of a sector is its level. Blue lines are links, and a dashed line has no road. Orange strongpoints belong to the playable test of M1. A small arrow marks a gate.

## How to make the list again

```sh
TILES=<local copy of all tiles> python3 tools/sectors.py    # after a change of the map
python3 tools/sectors.py --check                            # checks the list without the map
python3 tools/test_sectors.py                               # the tests
```

- Without `TILES` the tiles come from their host, as for `tools/tiles.mjs`.
- The tool needs Python 3 with NumPy, `models/` (`tools/models.mjs pull`) and `web/node_modules`.
- It reads no file of the old repository. The map data are `town_meta.json`, `town_relief.bin` and the models of `models.lock.json`, and the tiles of `web/tiles.json`.
- When a place breaks a limit, the tool names it and writes no file.

## How it works

1. `tools/sector_ground.mjs` calls the code of the page for the tiles and the site. It writes the ground round each strongpoint on a grid of 0.5 m: height, kind of ground, walls, trees, poles, water, gates.
2. `tools/sectors.py` has a table with id, names, seed point and wished strongpoint of each sector.
3. The border between two sectors is the exact line between their seed points. The fence cuts the outer sectors. So the sectors have no gap and do not overlap, and the nearest seed gives the sector of a point.
4. The strongpoint goes to the nearest legal place that has room for its breach places. A move does not change the level.
5. The breach places lie in front of the strongpoint where this is possible, on open ground and on the side of a neighbour. Each has 8 spots with the limits of [#116](https://github.com/edgarMeinart/Kalkune/issues/116).

## The strongpoints

Coordinates are game metres (x, z). "Solid" is the next wall, fence or other solid thing. "h" = a house hides this breach place from the strongpoint. "25 or more" is the end of the search.

| Sector | Strongpoint | Moved, m | Slope, % | House, m | Water, m | Solid, m | Tree, m | Breach places, m | Why it moved |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `home` | 14, -23 | 20.1 | 5.3 | 9.6 | 9.1 | 9.1 | 10.0 | 56, 63 h | a solid thing at 3.2 m, a hole in the ground, uneven by 0.41 m |
| `jubilejas` | 82, -156 | 9.0 | 2.7 | 9.6 | 25 or more | 9.6 | 7.8 | 74, 75 | a house at 1.6 m, a solid thing at 1.6 m, a tree or a pole at 0.5 m |
| `brick` | 45, -479 | 4.5 | 1.2 | 18.7 | 25 or more | 9.6 | 6.0 | 72, 64 | a solid thing at 5.1 m, a tree or a pole at 1.6 m |
| `manor` | -193, -262 | 0.0 | 4.5 | 21.8 | 25 or more | 9.0 | 6.9 | 57, 74 | |
| `tower` | -128, 158 | 0.0 | 1.6 | 25 or more | 23.1 | 25 or more | 13.3 | 71, 72 | |
| `lake_road` | 595, -46 | 5.4 | 1.2 | 9.8 | 25 or more | 6.0 | 20.0 | 64, 72 | a solid thing at 1.1 m |
| `brick_end` | 431, -408 | 8.5 | 6.2 | 21.5 | 25 or more | 6.0 | 9.1 | 46, 47 | a solid thing at 0.7 m, a tree or a pole at 1.1 m |
| `south_field` | 531, 365 | 0.0 | 1.5 | 14.9 | 25 or more | 14.9 | 9.6 | 74, 71, 75 | |
| `strad` | -239, 434 | 20.6 | 5.3 | 13.1 | 25 or more | 6.0 | 6.2 | 74, 68, 59 h | a solid thing at 0.5 m, a tree or a pole at 2.9 m |
| `darza` | -581, 326 | 14.4 | 2.8 | 10.2 | 25 or more | 9.7 | 6.1 | 75, 74, 76 | a tree or a pole at 0.5 m |
| `sidings` | -472, -413 | 9.4 | 1.3 | 23.1 | 25 or more | 6.4 | 6.0 | 59, 75 | a solid thing at 0.0 m |
| `tirgonu` | -450, -959 | 204 | 1.7 | 25 or more | 9.5 | 25 or more | 6.5 | 75, 74, 46 | no legal place of the same level with a way for a car in 80 m |
| `transporta` | -914, -665 | 6.4 | 5.8 | 20.1 | 9.3 | 11.1 | 9.7 | 46, 60, 70 | water at 2.9 m, a solid thing at 4.7 m, a tree or a pole at 5.7 m, uneven by 0.37 m |
| `birk` | -1430, -22 | 11.0 | 2.3 | 25 or more | 25 or more | 6.0 | 17.0 | 72, 74, 67 | a solid thing at 0.0 m |
| `mill` | 794, -785 | 5.0 | 3.3 | 25 or more | 12.0 | 6.8 | 6.5 | 56, 74 | water at 7.2 m, a solid thing at 5.5 m, a tree or a pole at 1.6 m, a slope of 23.3 % |
| `sands` | 1243, -376 | 7.1 | 8.3 | 25 or more | 25 or more | 7.5 | 7.6 | 73, 53 | a solid thing at 1.0 m, a tree or a pole at 2.2 m, uneven by 0.75 m |
| `michur` | 1390, 260 | 0.0 | 0.9 | 25 or more | 25 or more | 15.8 | 16.0 | 72, 73, 83 | |
| `lake` | 1786, 41 | 4.1 | 7.3 | 12.0 | 9.1 | 6.3 | 6.3 | 72, 66, 83 h | a house at 8.5 m, water at 5.0 m, a solid thing at 4.0 m, a tree or a pole at 5.0 m |
| `galdnieki` | 1180, 720 | 0.0 | 3.0 | 25 or more | 16.7 | 25 or more | 21.5 | 74, 59, 69 | |
| `stables` | 385, 1127 | 0.0 | 1.6 | 25 or more | 25 or more | 25 or more | 10.6 | 75, 71, 74 | |
| `papushina` | 290, 1814 | 4.0 | 1.5 | 25 or more | 25 or more | 12.4 | 6.0 | 74, 60, 63 | a tree or a pole at 2.0 m |
| `zemnieku` | -1011, 1388 | 11.7 | 0.7 | 11.4 | 25 or more | 10.5 | 6.0 | 51, 46, 78 h | a solid thing at 4.2 m, a tree or a pole at 4.0 m |
| `ziedoni` | -613, 2126 | 2.0 | 2.2 | 25 or more | 25 or more | 18.6 | 6.0 | 52, 48, 88 | a tree or a pole at 4.0 m |
| `muitas` | -1860, 709 | 5.1 | 4.5 | 20.2 | 25 or more | 19.8 | 6.1 | 46, 47, 89 | a tree or a pole at 2.2 m |
| `jeruzaleme` | -2654, -359 | 2.0 | 0.8 | 25 or more | 25 or more | 14.5 | 6.5 | 72, 70, 61 | a tree or a pole at 4.5 m |
| `bisu` | -1505, -994 | 9.2 | 0.5 | 25 or more | 25 or more | 6.4 | 7.6 | 73, 58, 69 | a solid thing at 0.0 m |
| `martas` | -1392, -1447 | 49.0 | 0.9 | 9.0 | 25 or more | 6.1 | 6.1 | 76, 47 | no way for a car from a road |
| `aptiekas` | -2079, -1388 | 14.3 | 2.1 | 12.2 | 25 or more | 6.2 | 6.7 | 54, 70, 68 h | no way for a car from a road |
| `lielaa` | -3260, -1230 | 0.0 | 0.5 | 25 or more | 25 or more | 6.5 | 6.7 | 51, 63, 76 | |

"Moved" counts from the table of the issue. The limits: slope below 10 % over 18 m, 9 m from a house and from water. New limits: 6 m from each solid thing and tree, and a way for a car of at most 50 m from a road.

![Each strongpoint from above](img/2026-12-28-sector-list/places.webp)

These pictures show the grid of the tool, not the game. North of the game (−z) is up, and a square has sides of 210 m. Blue circle: strongpoint and its direction. Orange: the spots. Violet: the place of a dealer or a vehicle. Red: solid. Dark red: too high for the dead to leap over.

## The sectors for the playable test of M1

| Sector | Level | Why |
| --- | --- | --- |
| `home` | 1 | The centre of the war. A yard between blocks of flats |
| `jubilejas` | 1 | 149 m from Home. A street with a shop and many corners. It is safe until the manor falls |
| `manor` | 1 | 316 m from Home, 318 m from `sidings`. A park with ponds, a road and thick walls |
| `tower` | 1 | 230 m from Home, 483 m from `darza`. An open field without cover |
| `sidings` | 2 | Held at the start. Railway tracks and a level crossing. It attacks the manor |
| `darza` | 2 | Held at the start. Gardens and small houses. It attacks the tower |

The distances are straight lines between the strongpoints. With these six sectors the players have two attacked places and two places to take back. `m1` in the file has the ids.

## Checks

| Check | Result |
| --- | --- |
| Two runs from an empty `build/sectors/` | The same bytes |
| `python3 tools/sectors.py --check` | The list is good, 0.04 s |
| `python3 tools/test_sectors.py` | 14 tests passed, 1.4 s |
| Area of the 29 polygons against the fence | 15.28 km², the same. Each inner side belongs to two sectors |
| Polygon against nearest seed, a point each 90 m | The same sector at each point |
| Links, rings, levels and numbers of breach places against the issue | All the same |
| Height of 95 places against the exported ground of the old game | Median difference 3 mm, largest 7 cm |
| Exact distance to the outlines of the map | Strongpoints: house 9.3 m, water 11.0 m. Spots: house 4.0 m, water 4.6 m |

- The other 10 places lie in the site, which that export does not have.
- "Exact distance" uses only the houses and waters of `town_meta.json`. The grid also has the small streams, so its distances to water are shorter.
- The first run took 105 s on the Linux computer, and a run with the ground from before 25 s. The file has 35 kB, or 17 kB with one language and without the spots.

## Known limits

- Nobody stood at the places in the game yet. The grid of 0.5 m does not show a thin wire or a small stone.
- A native speaker must check the names in Latvian and Russian.
- The place `c_strad` of the calls for help lies in `tower` and not in `strad`, 12 m from the border.
- `mill` and `transporta` have breach places on two opposite sides. Five breach places lie behind a house.
- The server does not read the file yet.

## Files

`tools/sectors.py`, `tools/sector_ground.mjs`, `tools/test_sectors.py`, `data/sectors.json`, `tools/check.sh`, `docs/tiles.md`.
