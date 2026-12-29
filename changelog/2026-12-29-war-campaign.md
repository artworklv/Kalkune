# The simulation of the war has the final operation of the server

Date: 2026-12-29. Pull request: open. Issues: [162](https://github.com/edgarMeinart/Kalkune/issues/162), [114](https://github.com/edgarMeinart/Kalkune/issues/114).

## What changes

Nothing changes for the player. In `tools/war_sim.py`, the final operation can stay open while its gate is free. It takes the time and the chance of an attempt at a sector of level 5. The report counts the operations for one victory.

## Results

100 simulated campaigns for each line, with all accepted rules and the commander. They are no measurement in the game.

| Group | Skill | Victories in 100 | Evenings: median (10 % to 90 %) | Prepared places that stand | Final operations for one victory |
| --- | --- | --- | --- | --- | --- |
| 1 player, 1 h | low | 98 | 33 (25 to 47) | 100 % | 1.98 |
| 1 player, 1 h | middle | 100 | 26 (20 to 36) | 100 % | 1.61 |
| 1 player, 1 h | high | 100 | 20 (15 to 24) | 100 % | 1.38 |
| 2 players, 2 h | low | 98 | 20 (13 to 28) | 90 % | 1.76 |
| 2 players, 2 h | middle | 100 | 11 (9 to 14) | 93 % | 1.58 |
| 2 players, 2 h | high | 100 | 9 (7 to 11) | 94 % | 1.48 |
| 4 players, 3 h | low | 99 | 14 (10 to 25) | 63 % | 1.54 |
| 4 players, 3 h | middle | 100 | 8 (6 to 10) | 75 % | 1.34 |
| 4 players, 3 h | high | 100 | 6 (5 to 7) | 82 % | 1.26 |
| 8 players, 4 h | low | 100 | 6 (5 to 9) | 61 % | 1.91 |
| 8 players, 4 h | middle | 100 | 4 (3 to 4) | 78 % | 1.37 |
| 8 players, 4 h | high | 100 | 3 (3 to 4) | 85 % | 1.31 |

In the second war another gate comes. In the simulation this costs at most 1 evening in the median.

## Checks

- `python3 tools/test_war_sim.py`: 50 tests pass, three of them new.

No screenshots: the change is not visible.

## Known limits

- The longer fights with 128 zombies are an assumption: 5 min more for each fight.
- The simulation does not know what happens when all players leave during the operation.
