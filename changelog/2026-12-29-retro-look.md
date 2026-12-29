# A retro look of the nineties

Date: 2026-12-29. Pull request: [244](https://github.com/edgarMeinart/Kalkune/pull/244).

## What changes

- Settings, Graphics: the breaker "Retro of the 90s" gives the picture large pixels, large texels near the eye, few colours with an ordered dither, and fuller, warmer colours. It is off by default.
- The slider "Retro: lines" sets the height of the picture in large pixels: 180 to 1080, 270 at first.
- It is a style only. The far plane, the LOD, the fog and the geometry stay the same. There is no vertex jitter and no affine mapping.
- The lens of a magnifying sight, the HUD and the signs stay sharp.

## How it works

- The world is drawn with all its pixels. The last pass (`game/environment/final.gdshader`) makes a large pixel from the mean of those in it. A smaller 3D picture would make the engine take coarser meshes sooner.
- `game/world/texels.gdshaderinc` makes the texels large near the eye only. Far away the mipmaps and the anisotropy are those of the normal look, so far things do not shimmer more.
- The global uniform `retro_texels` is 0 in the normal look.
- `tools/retro.mjs` takes both looks of the same moment from the same place and compares the numbers of the engine.

## Checks

- `tools/retro.mjs` at 13 places, also from 30 m and at night: the far plane (1200 m), the size of the 3D picture, the LOD threshold, the fog, the objects, the triangles and the draw calls are the same in both looks.
- `tools/check.sh` on a busy machine (load 14 to 21): 138 tests of the page passed; 24168 checks of the game passed and 6 failed, all of them on time, in `test_vehicles.gd` and `test_works.gd`. These two modules alone, again: 1069 passed, 0 failed.

## Known limits

- The frame time was not measured, in either look. The retro look does not make the game faster.

## Screenshots

The normal look is above, the retro look is below.

From 30 m:

![From 30 m](img/2026-12-29-retro-look/low.webp)

The far view at the sands:

![The sands](img/2026-12-29-retro-look/sands.webp)

From the roof:

![From the roof](img/2026-12-29-retro-look/roof.webp)

Near a wall:

![Near a wall](img/2026-12-29-retro-look/wall.webp)

At the tower:

![At the tower](img/2026-12-29-retro-look/foot.webp)

At night:

![At night](img/2026-12-29-retro-look/dark.webp)

In the game, the magnifying sight and the settings (retro look):

![In the game](img/2026-12-29-retro-look/game.webp)

![The magnifying sight](img/2026-12-29-retro-look/scope.webp)

![The settings](img/2026-12-29-retro-look/menu.webp)
