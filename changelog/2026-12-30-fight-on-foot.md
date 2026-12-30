# A fight on foot with 60 zombies costs less

Date: 2026-12-30.

## What changes

- The rule for crowds begins above 30 zombies, not above 64. The 12 nearest, all within 8 m, and each one that attacks, leaps or falls think as often as before. The others think half as often or less, and their picture glides between two thoughts.
- A zombie asks the physics for a shut door only near a door.
- The game looks 10 times in a second, not 60, for a window, a wall or a fence before the player. It needs this for the hint only: who jumps looks again at once.

## Checks

A march over open ground with 24 zombies, and the same march with 20 others behind them. A jump is how much farther than usual a zombie goes in one frame, as an angle that the player sees.

| From | Way, a few | Way, a crowd | Largest jump, a few | Largest jump, a crowd |
| --- | --- | --- | --- | --- |
| 11 to 19 m | 3.79 m | 3.83 m | 0.04 degrees | 0.08 degrees |
| 30 to 58 m | 6.71 m | 6.68 m | 0.26 degrees | 0.13 degrees |

`test_a_crowd_comes_as_fast_as_a_few` holds the way within 2 %. `test_the_squares_of_the_doors_hide_none` compares 3600 short ways at the doors with the answer of the physics.

All ten kinds of zombies did the same march. Their way in the crowd differs by 0.8 % at most, only that of the screamer from far away by 1.8 %. From far away the largest jump of a runner and of a screamer grows from 0.09 to 0.25 degrees. That is as much as a walker has without a crowd.

A fixed fight has 60 zombies, 115 shots of the AK-74M and one grenade in 600 frames. The page ran at half speed in Chrome on Linux, two runs of each version in turn.

| Place | Work of a frame before | Now | Frames over 25 ms before | Now |
| --- | --- | --- | --- | --- |
| Yard of house 16 | 28.3 and 26.8 ms | 25.5 and 25.5 ms | 72 and 61 % | 45 and 48 % |
| Tirgonu iela | 25.5 and 25.9 ms | 22.6 and 22.3 ms | 46 and 55 % | 23 and 24 % |

The course of the fight is not the same each time. With six dice the player killed 7 to 21 zombies before, and 11 to 17 now.
