# Larger assaults for groups

Date: 2026-12-29. Issue: [114](https://github.com/edgarMeinart/Kalkune/issues/114).

## What changes

`assault.base` in `data/war.json` is a table by the number of players at the sector. Before, it was 6 for all.

| Players at the sector | `assault.base` | Zombies of the largest assault, against before |
|---|---|---|
| 1 and 2 | 6 | the same |
| 3 | 9 | 30 % more |
| 4 | 13 | 69 % more |
| 8 | 17 | 109 % more |

- The smallest assaults stay the same for each group.
- The additional zombies come in the same time, so the fight is harder and not longer. At most 128 zombies live at one time, as before.
- The server must have the version with the table. An older server cannot read this file.

## Result of the simulation

100 wars for each row, low, middle and high skill. The simulation wins all wars.

| Players | Defences held, before | After | Hours of play to the victory, before | After |
|---|---|---|---|---|
| 4 | 84 / 95 / 97 % | 69 / 82 / 80 % | 31.8 / 18.4 / 12.4 | 33.6 / 18.4 / 13.1 |
| 8 | 94 / 99 / 100 % | 87 / 91 / 95 % | 16.6 / 9.6 / 8.4 | 16.6 / 12.4 / 8.4 |

The target is 75 % to 90 %. The eight players of the simulation go in two groups of four. No row shows eight players in one sector. The chances of the players are assumptions, and nobody played with these values.

## Files

- `data/war.json`: the table, and the `events` of the server that this copy did not have yet.
- `tools/war_sim.py`, `tools/test_war_sim.py`: the simulation reads the table.
