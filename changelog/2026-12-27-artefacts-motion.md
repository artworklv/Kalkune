# Black world at dusk, white squares on the minimap, grass that jumps

Date: 2026-12-27. Pull request: [28](https://github.com/edgarMeinart/Kalkune/pull/28)

## What changes

- The grass, the hands and at dusk the whole world do not turn black any more. This came each day at 16:52 of the game, 12 minutes after the start, and with rain or clouds in the night.
- The minimap has no white squares any more.
- The lawn does not jump for one frame at each 12 m of a drive. Before, the road was under tall grass and the lawn bare for that frame.
- No blades of grass stand in the air before walls and trees when a spectator flies more than 12 m over the ground.
- The world map (key M) opens with its ground also on a screen with a scale. Before, it threw away the ground that the minimap had.

## Cause

- **Black.** The engine draws the depth of all things first, and then the colours only where the depth is the same. `web/src/shaders.js` leaves out a draw call until its program is ready. When the program for the depth was ready and the one for the colours not, the thing had a depth and no colour: a flat black shape. The sun and the moon are one light. When neither shone (dusk, a cloudy night) the game switched this light off, and a world without this light needs another program for each material: 23 at once. So all was black until the driver had made them.
- **White squares.** A canvas keeps its draw calls until it is drawn again. The map threw away its oldest tiles after each picture, also those that it had just drawn: 20 of the 24 places in the memory are for the overview of the whole land, and in a car the minimap needs up to 9 tiles. The engine draws a texture that is gone as white.
- **Lawn.** The blades read their height from a small picture of the ground from above. The engine draws the viewports in the order of their nodes: first the world, then this picture. So for one frame the blades had the new middle and the old picture. The picture of the city and the scope came one frame late in the same way.
- **Blades in the air.** The picture holds a range of heights round the eye (12 m up and down). Ground outside of it got the height of the edge.

## How it works now

- The light of the sky is always there, with a strength of nearly 0 when nothing shines; the range of its shadow is then 1 m.
- A map tile that one of the two maps shows stays in the memory. Both maps use the same pixel ratio.
- `environment.feed(viewport)` tells the engine to draw a picture before the world that shows it: the lawn, the city, the scope.
- The picture of the ground holds 10 m over the eye to 54 m under it. Where the height is not known there are no blades.

## How it was found

`Page.startScreencast` of Chromium gives each frame that the page draws. Drives, walks and flights were recorded at the real speed (1280 × 720, RTX 4060, 75 to 110 frames/s): Moskvich by day, at night and in the rain, BTR at dusk, a walk in the yards, a run in the fog, two flights as a spectator, the first 30 s, fast turns, scope, car, house, map, far jumps; together 100 000 frames. A script marked each frame that differs from the frame before and after it, or has flat patches; the marked frames and samples of all runs were looked at.

| Artefact | Main, before | After |
| --- | --- | --- |
| White squares, 231 s in the Moskvich, yard to Grīva | 7 times | 0 times (228 s, the same way) |
| The last light goes (16:54): grass, trees, hands, houses black | more than 2 s, with stops of 0.6 s | 0 frames |
| First frame after a step of 13 m | the lawn of the old place | the lawn of the new place |
| Blades before walls from 25 m | yes | no |

`tools/flashes.mjs` finds the black world and the late lawn again: it compares each frame after a small change with the settled picture. Tests: `test_environment.gd` (the light is there at each hour in 3 weathers), `test_map.gd` (a tile that is shown stays).

The time of a frame is not longer. `tools/speed.mjs`, two runs each in turn, median ms, before → after (with the change of the next pull request in the second build): yard noon 8.7 and 8.3 → 7.9 and 8.1; yard at night 9.3 and 8.9 → 8.6 and 8.6; flat at night 8.7 and 7.3 → 7.3 and 7.3; stair at night 10.8 and 9.0 → 9.2 and 9.2; park 6.7 and 6.0 → 5.7 and 5.6; pond 7.8 and 7.6 → 7.0 and 7.0; street in Grīva 6.6 and 6.0 → 5.3 and 5.3.

## Pictures

The last light of the day goes: before and after:

![](img/2026-12-27-artefacts-motion/dusk.webp)

The minimap in a car:

![](img/2026-12-27-artefacts-motion/minimap.webp)

Three frames one after the other, 11 ms apart, before the repair (left and right side of the same view):

![](img/2026-12-27-artefacts-motion/lawn.webp)

A spectator 25 m over the ground, before and after:

![](img/2026-12-27-artefacts-motion/air.webp)

## Known limits

- When a player switches the shadows off in the settings, or a thing with a new shader comes for the first time, it is still black until its program is ready. The next pull request repairs this in `web/src/shaders.js`.
- The floor of the wood behind house 16 and the ploughed beds are very dark, as in the old game. That is their texture.
