# Pixels that a lamp does not reach

Date: 2026-12-28. Pull request: [74](https://github.com/edgarMeinart/Kalkune/pull/74). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- A frame in a room, on the stairs and in the yard at night takes less time. The picture stays the same.

## Cause

The Compatibility renderer of Godot draws a thing once more for each lamp with a shadow near it, and once more for the sun after the lamps. Each time it runs the whole code of the material: textures, dirt, wetness and the table of the lamps.

Up to 3 lamps have a shadow. Most pixels in their range are behind a wall or a floor. The light there is 0, but the full code ran for it. The moon had the same cost in a room that it does not reach.

## Repair

`web/src/passes.js` changes the text of these programs. A pass that only adds light reads the shadow first. When the light is 0, the pixel ends. The rule has 3 parts:

1. The point is outside of the range of the lamp.
2. The shadow map says that the point is fully dark.
3. The sun or the moon has the strength 0.

A pixel goes on when a pixel beside it has light, because the graphics card takes the size of a texture from the neighbours. The first pass of a thing is as before.

## Measurement

**Correction:** the build "before" always ran first or after the old game, and the port is slower then. So these differences are too large. All 4 pull requests together were [measured again](2026-12-28-mac-again.md).

Mac with an M1 Pro, Chrome with Metal, window 1728 x 1000 at pixel ratio 2, no other browser on the computer. Median time between two frames in ms, 2 rounds in turn. The old game ran without its dynamic resolution, with the same number of pixels.

| Place | Before | After | Old game |
| --- | --- | --- | --- |
| Flat at night | 43, 46 | 31, 36 | 14, 17 |
| Stairs at night | 44, 52 | 37, 42 | 24, 27 |
| Yard at night | 85, 88 | 58, 67 | 33, 38 |
| Yard at noon | 28, 32 | 25, 26 | 25, 24 |
| Park at noon | 28, 32 | 25, 26 | 25, 25 |

All values of the second round are higher, also for the old game.

## Pictures

Before (left) and after (right), on the Mac. The pictures differ only by the grain of the picture and by the movement of the gun:

![](img/2026-12-28-lamp-pixels/pairs.webp)

## Checks

- `web/test/shaders.test.mjs`: the joined programs, 15 tests.
- The console of the page had no error and no warning of the engine in 4 visits.

## Known limits

- At night the port is still slower than the old game. The next costs are the shadow maps, which the engine draws in each frame.
