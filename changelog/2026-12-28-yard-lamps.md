# A map of the lamps of the yard

Date: 2026-12-28. Pull request: [77](https://github.com/edgarMeinart/Kalkune/pull/77). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- A frame in the yard and on a street at night takes less time. The picture stays the same.

## Cause

The yard has 34 lamps. Each pixel outside read the place of all of them from a texture to find those in reach. The lamps with a shadow and the moon draw a thing again, so some pixels did this 2 or 3 times. Without this loop, the yard at night needed 20 ms less on a Mac.

## Repair

The table of the lamps (`lamp_data`) has one more column. It is a map of the yard with squares of 8 m, 32 x 48 of them. A square names the lamps that reach it. The most in one square is 4. A pixel reads its square and asks only these lamps.

- `game/lamps/lamps.gd` writes the map one time at the start. It reports an error when a lamp is outside of the map or when a square has more than 4 lamps.
- `game/world/lamplight.gdshaderinc` reads it. No shader needs one more texture unit.
- The 8 lamps of the nearest roads are not in the map, because they change. A pixel asks each of them that is lit, as before.
- By day no lamp is lit, and a pixel asks none.

## Measurement

**Correction:** the build "before" always ran first or after the old game, and the port is slower then. So these differences are too large. All 4 pull requests together were [measured again](2026-12-28-mac-again.md).

Mac with an M1 Pro, Chrome with Metal, window 1728 x 1000 at pixel ratio 2, no other browser on the computer. Both builds have the repair of [74](https://github.com/edgarMeinart/Kalkune/pull/74). Median time between two frames in ms, 2 rounds in turn:

| Place | Before | After |
| --- | --- | --- |
| Yard at night | 76, 67 | 54, 54 |
| Street lamp in Grīva | 30, 24 | 20, 20 |
| Yard at noon | 32, 27 | 27, 29 |
| Park at noon | 33, 26 | 27, 28 |

The first visit of round 1 was slow at each place. The values by day show no clear change.

## Pictures

Before (left) and after (right), on the Mac. The yard differs by at most 3 of 255 after the grain of the picture is averaged:

![](img/2026-12-28-yard-lamps/pairs.webp)

## Checks

- `ONLY=lamps` tests of the game: 181 passed, 0 failed.
- The console of the page had no error and no warning of the engine in 4 visits.

## Known limits

- The old game needed 33 to 38 ms in the yard at night on the same Mac.
