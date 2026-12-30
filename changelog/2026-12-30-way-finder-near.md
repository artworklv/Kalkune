# The way finder looks at the near bodies only

Date: 2026-12-30.

## The fault

The way finder tells its worker which walls are near the player. For this it looked at all bodies of the loaded town, one after the other and without an end. The town has 11 500 of them. This took about 1 ms of each frame, also when the player stood still and nobody fired.

## What changes

- The way finder (`game/zombies/way_finder.gd`) has a short list of the bodies near the player and looks at these all the time.
- It looks at all bodies only when the player went 10 m. A new body gets its look at once.

## Checks

The time of the look in one frame, in the yard of house 16, in Chrome on Linux:

| | Before | Now |
| --- | --- | --- |
| The player stands | 0.87 ms | 0.27 ms |
| The player walks | 1.11 ms | 0.60 ms |

A new test goes past 400 bodies while some of them go away. No near one is missed.
