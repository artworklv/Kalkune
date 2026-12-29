# The simulation of the war has the final operation of the server

Date: 2026-12-29. Pull request: open. Issues: [162](https://github.com/edgarMeinart/Kalkune/issues/162), [114](https://github.com/edgarMeinart/Kalkune/issues/114).

## What changes

Nothing changes for the player. In `tools/war_sim.py`, the final operation opens once, and after a defeat it waits for the same gate. It takes the time and the chance of an attempt at a sector of level 5. The report counts the operations for one victory.

## Results

100 simulated campaigns for each line, with all accepted rules and the commander. They are no measurement in the game.

| Group | Skill | Victories in 100 | Evenings: median (10 % to 90 %) | Prepared places that stand | Final operations for one victory |
| --- | --- | --- | --- | --- | --- |
| 1 player, 1 h | low | 100 | 33 (25 to 44) | 100 % | 1.9 |
| 1 player, 1 h | middle | 100 | 26 (20 to 36) | 100 % | 1.58 |
| 1 player, 1 h | high | 100 | 19 (15 to 23) | 100 % | 1.38 |
| 2 players, 2 h | low | 100 | 19 (13 to 27) | 90 % | 1.89 |
| 2 players, 2 h | middle | 100 | 11 (9 to 14) | 94 % | 1.48 |
| 2 players, 2 h | high | 100 | 8 (7 to 10) | 94 % | 1.47 |
| 4 players, 3 h | low | 100 | 14 (10 to 23) | 64 % | 1.57 |
| 4 players, 3 h | middle | 100 | 8 (6 to 10) | 75 % | 1.26 |
| 4 players, 3 h | high | 100 | 6 (5 to 7) | 82 % | 1.25 |
| 8 players, 4 h | low | 100 | 6 (4 to 8) | 61 % | 1.82 |
| 8 players, 4 h | middle | 100 | 4 (3 to 4) | 78 % | 1.45 |
| 8 players, 4 h | high | 100 | 3 (3 to 4) | 84 % | 1.36 |

In the second war another gate comes. In the simulation this costs at most 1 evening in the median.

## Checks

- `python3 tools/test_war_sim.py`: 50 tests pass, three of them new.

No screenshots: the change is not visible.

## Known limits

- The longer fights with 128 zombies are an assumption: 5 min more for each fight.
- The simulation does not know what happens when all players leave during the operation.
