# Only a lamp whose light you see has a shadow

Date: 2026-12-28. Pull request: [82](https://github.com/edgarMeinart/Kalkune/pull/82). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- A frame in a flat at night takes less time.
- The window of the stairs mirrors the lamp of the stairs again, as in the old game.

## Cause

The 3 lamps near the eye have a real light with a shadow. The rule took the nearest ones of the storey. In a room with shut doors 2 of the 3 lamps were behind a wall. Nobody saw their light. But the engine draws each thing near such a lamp once more, and it draws the 6 sides of its shadow map when a body moves.

On the stairs a lamp of a flat behind the wall had taken the place of a lamp of the stairs. So the window did not mirror this lamp.

## Repair

`game/lamps/lamps.gd` sends 3 rays in each frame from the eye. One half goes into the view, the other half to all sides, for the next turn of the player. When a ray ends at a point, a second ray goes from there to each lamp in reach. If nothing is between them, the light of this lamp is in the view, and the lamp can have a shadow for the next 4 s. So a lamp behind an open door, a window or a hole keeps its shadow.

A lamp of the room of the player always counts. A lamp without a shadow shines in its own room as before.

## Measurement

Mac with an M1 Pro, Chrome with Metal, window 1728 x 1000 at pixel ratio 2, no other browser on the computer. The first page of the browser does not count. The builds ran in a mixed order, and each page was at each place 2 times. Each value is the median of the 4 medians of 100 frames, in ms, with the range. The old game ran without its dynamic resolution, with the same number of pixels.

| Place | Before | After | Old game |
| --- | --- | --- | --- |
| Flat at night | 29.7 (29.7 to 29.7) | 22.8 (22.6 to 23.2) | 17.0 (16.8 to 17.6) |
| Stairs at night | 37.7 (37.0 to 38.5) | 37.5 (36.9 to 38.0) | 27.5 (26.8 to 27.6) |
| Yard at night | 42.8 (42.7 to 42.9) | 42.4 (42.4 to 43.1) | 38.1 (37.5 to 38.6) |

On the stairs and in the yard the time is the same.

## Pictures

Before (left) and after (right), on the Mac:

![](img/2026-12-28-seen-lamps/pairs.webp)

The window of the stairs: before, after, the old game:

![](img/2026-12-28-seen-lamps/window.webp)

## Checks

- `ONLY=lamps` tests of the game: 184 passed, 0 failed. New: a lamp behind a wall has no shadow, and it gets one when a ray finds its light.

## Known limits

- When a door opens, the lamp of the next room has its shadow after about half a second. Its light is there at once.
