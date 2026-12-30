# The zombies of the first fight know their way at once

Date: 2026-12-30.

## The fault

The way finder needs the box of each solid body of the loaded town, 11 500 of them. It began to measure them only when the first zombie came, and it gave no way before it had all of them. On a slow computer this took 16 s. Until then the zombies walked without a way, up to 13 degrees beside the line to the player. The work took up to 2 ms of each frame in the first fight.

## What changes

- While there is no zombie, the way finder measures the bodies in small parts, 0.3 ms of a frame. The town needs 0.3 to 0.4 s in total.
- The zombies of the first fight come straight at the player.
- A vehicle asks only the waters near each wheel for their depth, not all 108 of the map.

## Checks

The fixed scene drives the BTR 160 m through 30 zombies in 600 frames, at half speed in Chrome on Linux.

| Code | First way at frame | Run over | Work for the zombies |
| --- | --- | --- | --- |
| Before | 484 | 18 | 5.7 ms |
| Before, all measured first | 0 | 23 and 25 | 3.6 and 3.8 ms |
| Now | 0 | 24 | 3.7 ms |
| Now, with nothing measured | 482 and 487 | 14 and 15 | 5.8 and 6.1 ms |

So the higher number of zombies under the wheels comes from the ways. The code of the vehicles did not change. The whole work of a frame was 23.3 to 23.9 ms in three runs before. It is 22.0 to 22.9 ms in three runs now. A page that measured all bodies before the fight does not gain this time.

The depth of the water is the same at 20 000 random places. `test_the_squares_of_the_waters_change_no_depth` in `game/tests/test_territory.gd` compares it at the shores, on dry land, and for a car that goes into each water of the map.
