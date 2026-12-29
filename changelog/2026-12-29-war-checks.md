# The simulation checks the night, larger hordes and bosses

Date: 2026-12-29. Pull request: open. Issues: [113](https://github.com/edgarMeinart/Kalkune/issues/113), [157](https://github.com/edgarMeinart/Kalkune/issues/157), [185](https://github.com/edgarMeinart/Kalkune/issues/185), [192](https://github.com/edgarMeinart/Kalkune/issues/192).

## What changes

Nothing changes for the player. `tools/war_sim.py` can calculate the weak neighbour, places without a road, longer fights and bosses in the counterattack. [How to use it](../docs/war-sim.md).

## Results

These numbers come from a simulation. They are no measurement in the game. Low skill, all rules together, victories in 100 campaigns:

| Group | `send` 0.60 | `send` 0.57 | `send` 0.55 |
| --- | --- | --- | --- |
| 1 player, 2 h | 89 | 98 | 100 |
| 2 players, 2 h | 71 | 99 | 100 |
| 4 players, 3 h | 76 | 98 | 100 |

`send` is the part of its strength that a held place sends to an attack. An attempt takes 5 min more here. Each boss takes 1.5 min and 10 points of the chance. These costs are assumptions.

## Checks

- `python3 -m unittest discover -s tools -p 'test_*.py'`: 55 tests pass, 41 of them for this tool.

No screenshots: the change is not visible.

## Known limits

- `data/war.json` has no new value in this change.
- Nobody measured the chance of people against a boss.
