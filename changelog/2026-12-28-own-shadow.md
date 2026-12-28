# The shadow of the own body

Date: 2026-12-28. Pull request: [76](https://github.com/edgarMeinart/Kalkune/pull/76). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- The body that casts the shadow of the own player has the first coarser level of its mesh. The old game does the same (`setLevel(this.group, 1)` in `actors.js`).
- This body does not breathe when the player stands still for 1 s. It moves again with the first movement, look or action.

## Cause

The engine draws the shadow map of a lamp again when a thing near the lamp moves. A map has 6 sides, and 3 lamps have a shadow. The own body moved in each frame, because it breathes. So a flat at night had 18 sides with 5 million triangles in each frame.

The engine takes the level of detail by the distance from the eye. The own body is at the eye, so it always had the finest mesh.

## Measurement

**Correction:** the build "before" always ran first or after the old game, and the port is slower then. So these differences are too large. All 4 pull requests together were [measured again](2026-12-28-mac-again.md).

Mac with an M1 Pro, Chrome with Metal, window 1728 x 1000 at pixel ratio 2, no other browser on the computer. Median time between two frames in ms. This is the second round, in which the computer kept its speed.

| Place | Before | After | After, the view turns | Triangles before | Triangles after |
| --- | --- | --- | --- | --- | --- |
| Flat at night | 29.7 | 28.2 | 29.7 | 8.1 million | 3.1 million |
| Stairs at night | 40.3 | 36.6 | 40.0 | 10.7 million | 5.2 million |
| Yard at night | 67.2 | 64.8 | 67.0 | 7.9 million | 4.2 million |

While the view turns, the time is as before: then the body moves and the maps are drawn again.

## Pictures

Before (left) and after (right), on the Mac. The shadow of the player is at the lower left on the stairs:

![](img/2026-12-28-own-shadow/pairs.webp)

## Checks

- `ONLY=players` tests of the game: 113 passed, 0 failed. New: the shadow rests, uses a door with the player and turns with him.

## Known limits

- Another body near a lamp has the same cost as before.
