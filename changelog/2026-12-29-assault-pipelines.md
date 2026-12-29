# An assault without render pipelines that are made again

Date: 2026-12-29. Pull request: [238](https://github.com/edgarMeinart/Kalkune/pull/238). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- An assault of the dead at house 16, with a squad, walls and C4 in the hand, is about 2 ms faster by day in Chrome on a Mac. At night and in the seconds after a blast it is as fast as before. The picture stays the same.

## Cause

Chrome on a Mac keeps at most 96 render pipelines. A view that needs more makes all of them again in each frame. The assault needed 101 to 106, so Chrome made 96 to 101 of them again in each frame, from the first zombie to the last.

## Repair

- The dead, the stumps of their limbs and the torn parts are one shader. The torn parts are drawn as a MultiMesh, as the dead are.
- The pieces of a blast and the soil round a crater have the shader of the holes of the dead.
- Flames, smoke and sparks are one shader with a premultiplied colour. The mist that takes the fog of the engine stays apart.
- The willows at the pond are a cut-out thing of the site.
- The panes, the windows of the far houses and the film of the lake are one shader.
- Meshes of one shader have one form of the vertices: C4 and the radio in the hand, the glass of the BTR, the road signs, the things in the shops, soot and pits.
- The city on the other bank draws near the player only what the camera reaches. Its lights are hidden while they are off.
- `tools/pipelines.mjs` has the place `assault`: it makes the fight from the events of a server, by day and at night. With `--memory 3` the fight goes on for 3 minutes with the player among the squad, and the memory must stay flat.

## Measurement

`tools/pipelines.mjs`, the most pipelines in a view / pipelines that a Mac makes again in a frame:

| Assault | Before | After |
| --- | --- | --- |
| Noon, C4 in the hand | 101 / 96 | 84 / 0 |
| Noon, the guns fire | 103 / 96 | 88 / 0 |
| Noon, 5 s after a blast | 106 / 97 | 86 / 0 |
| Night, C4 in the hand | 105 / 99 | 87 / 0 |
| Night, the guns fire | 105 / 99 | 89 / 0 |
| Night, 5 s after a blast | 106 / 101 | 87 / 0 |

The other places, with 8 walls and a squad:

| Place | Before | After |
| --- | --- | --- |
| House 16, breach 1, noon | 87 | 78 |
| House 16, strongpoint, night | 81 | 74 |
| Manor, strongpoint, noon | 76 | 71 |
| Jubilejas, strongpoint, night | 90 | 81 |
| Tower, breach 1, noon | 88 | 79 |
| Darza, strongpoint, night | 78 | 72 |


The time of a frame on a MacBook (M1 Pro, Chrome, 2880 × 1800, no limit of the frames): 3 pages of each build in turn, the mean of the 3 pages. The pages of one build differ by up to 2.5 ms.

| Assault | Before | After |
| --- | --- | --- |
| Noon, C4 in the hand | 23.3 ms | 21.8 ms |
| Noon, the guns fire | 24.1 ms | 22.1 ms |
| Noon, 5 s after a blast | 24.4 ms | 25.1 ms |
| Night, C4 in the hand | 24.9 ms | 25.6 ms |
| Night, the guns fire | 24.9 ms | 25.1 ms |
| Night, 5 s after a blast | 28.5 ms | 29.0 ms |

So the gain is 1.5 to 2 ms by day. At night and after a blast there is none: the differences are smaller than those between two pages of one build.

The memory in 3 minutes of this fight, with the repair of the names of the squad ([239](https://github.com/edgarMeinart/Kalkune/pull/239)): 927 MB of the engine and 1.3 GB of the card at the start and at the end. Without that repair the same check needs 1989 MB after one minute, then the page dies.

## Known limits

- We do not know yet what limits the frame at night and after a blast.

## Pictures

Left before, right after, with a clock that stands still: a blast, a flare at night, the willow, torn parts, all pieces of a blast, the panes of a house. The gun moves a little by itself, and the grain is different in each picture.

![Before and after](img/2026-12-29-assault-pipelines/views.webp)
