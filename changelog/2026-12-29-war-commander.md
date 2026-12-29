# The simulation of the war knows the commander of the horde

Date: 2026-12-29. Pull request: open. Issues: [145](https://github.com/edgarMeinart/Kalkune/issues/145), [146](https://github.com/edgarMeinart/Kalkune/issues/146), [147](https://github.com/edgarMeinart/Kalkune/issues/147).

## What changes

Nothing changes for the player. `tools/war_sim.py` can calculate a war where the commander by rules selects the attacks. `data/commanders.json` is a copy of the file of the server.

## Results

100 simulated campaigns for each line, with all accepted rules. They are no measurement in the game.

| Group | Skill | Without him: victories, median evenings, armed places that stand | With him, his `night` 0 |
| --- | --- | --- | --- |
| 1 player, 2 h | low | 98, 23, 100 % | 100, 18.5, 100 % |
| 2 players, 2 h | low | 99, 22, 89 % | 98, 19, 92 % |
| 4 players, 3 h | middle | 100, 9, 73 % | 100, 7, 80 % |
| 8 players, 4 h | low | 100, 7, 56 % | 100, 7, 50 % |
| 8 players, 4 h | middle | 100, 4, 72 % | 100, 4, 64 % |

With his present value `night` 0.2, 8 players of low skill win 95 campaigns, and 36 % of their armed places stand.

## Checks

- `python3 -m unittest discover -s tools -p 'test_*.py'`: 59 tests pass, 45 of them for this tool.
- The variants without him give the same results as before in 36 campaigns.

No screenshots: the change is not visible.

## Known limits

- The simulation does not know the memory of turrets and cars, and a cut road has no effect.
