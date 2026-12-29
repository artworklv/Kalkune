# A shared white texture: 2 to 4 ms less in a frame on a Mac

Date: 2026-12-29. Pull request: [PRNUM](https://github.com/edgarMeinart/Kalkune/pull/PRNUM). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- The game runs faster in Chrome on a Mac where many parts of the site are in the view. The picture stays the same.

## Cause

The engine gives one white texture of 4 x 4 pixels to each sampler that has no texture. In the shader of the site two samplers got it: `orm_map` with one filter, and `parts` with another one. In WebGL the filter belongs to the texture. So the engine changed the filter 2 times for each draw call. In a frame at the manor that were 13,301 calls of WebGL for this one texture, of 58,700 in all.

## Repair

`parts` has a texture of its own, 1 x 1 pixel, when the material has no moving parts (`game/world/site.gd`). A new line in `docs/modules.md` tells the rule for all shaders.

## Measurement

Mac with an M1 Pro, Chrome with Metal, 2160 x 1350 pixels, no limit of 60 Hz, dynamic resolution off. 3 pages of each build in turn, median in ms. Both builds have the repair of [the render pipelines](2026-12-29-pipelines.md), and "at the start" is the build before both.

| Place | At the start | Before | After |
| --- | --- | --- | --- |
| Manor, strongpoint | 35.2 | 28.7 | 25.3 |
| Jubilejas, strongpoint | 32.0 | 24.0 | 22.0 |
| Tower, strongpoint | 28.4 | 20.5 | 18.5 |
| Tower, breach 1 | 28.5 | 20.5 | 18.9 |
| House 16, breach 1 | 31.7 | 28.8 | 26.3 |

A test on one page, where only these calls change, gives the same: 3.6 ms less at the manor and 3.9 ms at house 16.

This is what a player sees, at 60 Hz with the dynamic resolution. The size is the part of the full picture that the game uses when it is too slow, 0.60 is the smallest.

| Place | Frame at the start | Size | Frame now | Size |
| --- | --- | --- | --- | --- |
| Tower, strongpoint | 33.3 ms | 0.60 | 16.7 ms | 1.00 |
| Tower, breach 1 | 33.3 ms | 0.60 | 16.7 ms | 0.85 |
| Jubilejas, strongpoint | 33.3 ms | 0.60 | 16.7 ms | 0.60 |
| Manor, strongpoint | 33.3 ms | 0.60 | 16.7 ms | 0.60 |
| House 16, breach 1 | 33.3 ms | 0.60 | 16.8 ms | 0.60 |
| House 16, strongpoint, noon | 16.7 ms | 0.60 | 16.7 ms | 1.00 |
| House 16, strongpoint, night | 16.7 ms | 0.60 | 16.7 ms | 0.95 |

At the manor and at breach 1 of house 16 some frames still take 33 ms.
