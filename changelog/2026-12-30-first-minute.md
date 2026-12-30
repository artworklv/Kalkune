# Fewer long frames in the first minute

Date: 2026-12-30.

## The fault

In the first minute of the game many frames were long. On the Mac of a player it was each fifth one. No single work was the reason. Many small works came again and again, and two or more of them met in one frame.

## What changes

- `Pace.turn()` (`game/core/pace.gd`) lets only one work with a beat run in a frame: the sounds of the place, the plan of the rooms, the lamps, the doors.
- The search for a thing that the player can use asked 13 modules in each frame. Now it runs ten times in a second, and at once when he presses the key (`game/main.gd`).
- The houses and the trees of a new tile come in small parts. The rooms and the new things of the territory have one budget.
- When a tile goes away, the game looks only at its own doors, not at all of them.
- A worker opens the pictures of the soil. In the page each of them took 20 ms of a frame.
- After a long frame the physics makes 4 steps at most, before it was 8. So one long frame does not make the next one long. Below 15 frames in a second the game gets slower.

## Checks

The page ran at half speed in Chrome on Linux, two runs of each version in turn. A frame is late when it takes more than 1.5 times the median.

| | Before | Now |
| --- | --- | --- |
| Late frames, the first 20 s | 6.9 and 9.3 % | 6.3 and 5.0 % |
| Late frames, 20 to 40 s | 4.9 and 3.6 % | 1.1 and 2.8 % |
| Median frame of a drive at 20 m/s | 17.4 and 17.5 ms | 13.8 and 16.6 ms |

- The late frames of a drive did not change clearly: 12.7 and 6.3 % before, 7.1 and 13.5 % now.
- We have no number from a Mac yet.
