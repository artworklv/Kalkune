# A bullet looks only at the things near its way

Date: 2026-12-30.

## The fault

Each bullet asks in each frame of its flight which lamps, meters, panes and fences it breaks. It did the exact test for all lamps and meters of a house, and it looked at all loaded houses of the town. When the big gun of the BTR fires, about 6 bullets are in the air. At half speed these questions took 6.4 ms of each frame.

## What changes

- A quick look with plain numbers leaves out the lamps, meters and panes that are far from the way. The exact test of the others is the same as before.
- Only the houses and the fences of the map tiles below the way are in the test.
- The way finder of the zombies makes no new list for each door that did not change.

## Checks

Old and new code got the same 28 500 random shots with fixed dice, at four places in the town, and also with broken lamps. Each answer was the same. For one bullet at house 16 the four tests took about 510 microseconds before and 190 now.

`test_a_quick_look_loses_no_hit` in `game/tests/test_lamps.gd` compares the lamps and the meters with the exact test of all of them. It fails when the quick look is too narrow.

The page ran at half speed in Chrome on Linux, two runs with the old code and two with the new code in turn. While the big gun fires at the zombies, the work for the vehicles was 5.6 and 5.8 ms in a frame before. Now it is 2.9 and 2.6 ms. The whole work of the page was 25.6 and 27.8 ms in a frame. Now it is 22.9 and 22.8 ms. Without shots, and when the BTR drives through the zombies, there is no clear change.
