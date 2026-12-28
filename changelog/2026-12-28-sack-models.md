# The models of the sandbag walls

Date: 2026-12-28. Pull request: [#179](https://github.com/edgarMeinart/Kalkune/pull/179). Issue: [#123](https://github.com/edgarMeinart/Kalkune/issues/123), part of [#94](https://github.com/edgarMeinart/Kalkune/issues/94).

## What changes

Nothing changes for the player yet: no wall stands in the game before [#124](https://github.com/edgarMeinart/Kalkune/issues/124). This change adds the models, their textures and their shader.

- `sacks.glb` has four sacks in two levels of detail: flat, with a tied ear, with a sagging end, and torn with sand in the tear.
- It also has each piece of a wall as one mesh for the distance: straight, corner, low and embrasure. Each piece has five stages: whole, torn, half, stump and heap.
- `game/works/sacks.gd` loads the file. `game/works/sack.gdshader` gives each sack its tone, its dirt, its sag and its wear. Wet burlap is darker and less rough.

The test wall has 24 sacks and stands on the meadow west of house 20. This is the web build at noon:

![The test wall at noon](img/2026-12-28-sack-models/wall-noon.webp)

At 21:00, in rain, in fog, and the other side at noon:

![The test wall at night, in rain and in fog](img/2026-12-28-sack-models/wall-skies.webp)

The four shapes, clean in front and dirty behind:

![The four sacks](img/2026-12-28-sack-models/sacks.webp)

Level 0 (left) and level 1 (right) at 12 m, enlarged two times:

![The two levels at 12 m](img/2026-12-28-sack-models/levels-12m.webp)

All pieces and stages as far meshes: at 6 m (upper four pictures) and at 40 m, enlarged four times (lower four). In the game they show only above 40 m.

![The far meshes at noon](img/2026-12-28-sack-models/pieces-noon.webp)

The same at 6 m at 21:00 (upper four) and in rain (lower four):

![The far meshes at night and in rain](img/2026-12-28-sack-models/pieces-night-rain.webp)

The owner agreed with the look of the wall on 2026-12-28.

## How the models are made

`blender/build_sacks.py` of `kalkune-16` makes the file again without a window. It took 9 min on our Linux computer. Two complete runs gave the same file, byte for byte.

1. A cloth simulation fills two sheets with sand between a floor, a plate and four neighbours. It is part of the script and not the cloth of Blender, because fixed seeds then give the same folds in each run.
2. The light meshes take their points from the grid of the cloth. Cycles bakes the folds and the hollows of the heavy meshes into the textures.
3. The far meshes get their textures from the heavy sacks of the whole piece.

The cloth is `hessian_230` and the sand is `gravelly_sand`, both from Poly Haven (CC0). `tools/assets.lock.json` of `kalkune-16` has their addresses and hashes.

## Measurements

| Item | Limit | Result |
| --- | --- | --- |
| Triangles, level 0 | 420 | 364 to 412 |
| Triangles, level 1 | 120 | 112 to 120 |
| Triangles of a whole piece, level 2 | 90 | 66 to 86 |
| Open edges | only at the tear | 0, and 22 and 8 at `sack_torn` |
| Change of the outline between levels 0 and 1 at 12 m | less than 2 px | 1.12 to 1.55 px |
| Mean colour in linear light | 0.30 to 0.45 | 0.345 near, 0.330 far |
| Download of `sacks.glb` | 1.2 MB | 0.58 MB |
| Memory of the textures on a desktop card | 3 MB | 1.31 MB |
| Materials | 2 | 2, with one shader |
| Textures of a program, with the limits of a Mac | 16 | 13 |

The outline was measured in 26 directions at 1080 lines and a view of 72° upright. The review of `blender-asset-qa` passes for all 28 meshes. It warns about shared places in the texture of the far meshes. This is on purpose: the back of a wall uses the picture of its front.

`sacks.glb` is not in the list `EARLY`, so the page does not load it at the start. The code of the game grows by 11 KB (8 KB on the way).

## Differences from the issue

- 20 far meshes and not 16. The server has a heap at 0 health that stays for 10 min. Without its own mesh it would disappear at 40 m.
- A texel is 2.3 mm and not 1.6 mm. Three different sheets of cloth and the ear must share the 512 px.
- The embrasure has 1.45 m, as in `data/prices.json` of the server.

## Known limits

- The heaps and the sand look grey-blue in the low sun, as other surfaces that look up.

## Files

`game/works/sacks.gd`, `game/works/sack.gdshader`, `game/environment/weather_table.gd`, `game/tests/test_works.gd`, `game/tests/sack_wall.gd`, `tools/sacks.mjs`, `tools/textures.mjs`, `models.lock.json`, `docs/modules.md`. In `kalkune-16`: `blender/build_sacks.py`, `tools/pack_glb.sh`, `tools/fetch_assets.py`.
