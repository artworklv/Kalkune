# The town is checked and released in this repository

Date: 2026-12-28. Pull request: [#250](https://github.com/edgarMeinart/Kalkune/pull/250)

## What changes

Nothing for the player. The street harness builds the detailed town with Blender in `kalkune-16`. Until now it checked the tiles in the old game and released them there. The old page is closed, so the checks, the pictures and the release go through this game.

- `tools/doubled.mjs` looks for two faces in one plane (they flicker) from the sides and the rooms of houses and from given points. It reads the meshes that the page gets from its worker and draws them in software: no browser, no graphics card. In each view that has a wall in its middle it puts a copy on this wall and must find it.
- `tools/views.mjs` makes pictures of the web build from given points and fails when a tile does not load or the console has an error.
- `tools/models.mjs take <web/public of kalkune-16> <file>...` takes only the named files. `snapshot` brings all models of the old game back, also those that this repository changed since.
- `tools/tour.mjs` takes the browser profile of the queue by itself.
- The bot has its own page: [a bot for the streets](2026-12-28-walk.md).

## How it was checked

- `web/test/doubled.test.mjs`: two walls in one plane are found with their names; walls 5 mm apart, walls that meet at a line and walls behind the camera are no fault; a floor under the camera is seen to its near end.
- The finished build of the town (319 tiles, not released yet): 54 views of the 27 houses of a block in 22 s, 0 doubled faces, 29 of 29 planted faces found.
- `tools/models.mjs take` without a file changes no byte of `models.lock.json`.
- The roles of the harness on 3 blocks: a block of houses in 60 s, a junction block in 44 s, a block with a yard without a gate stops with this fault.

No screenshots: the change is not visible.
