# The simulation of the war counts the rounds of the squads

Date: 2026-12-28. Pull request: open. Issues: [131](https://github.com/edgarMeinart/Kalkune/issues/131), [114](https://github.com/edgarMeinart/Kalkune/issues/114).

## What changes

Nothing changes for the player. `tools/war_sim.py` has the rule of the server for the rounds of a squad. A squad has 1500 rounds and uses 20 for each zombie that it kills. Without rounds, its sector loses 1.5 times as much. A free sector gets 20 rounds back in each quiet step of 20 s.

## Files

- `tools/war_sim.py`: the rule in the study `proposal`, and two new lines of this study.
- `tools/test_war_sim.py`: two new tests. One has the five rows of the server.
- `docs/war-sim.md`: the rule.

## Results

These are victories in 100 simulated campaigns with players of low skill. They are no measurement in the game.

| Group | Without the rule | 900 rounds | 1500 rounds |
| --- | --- | --- | --- |
| 1 player, 1 h, at most 60 evenings | 23 | 0 | 19 |
| 1 player, 2 h, at most 45 evenings | 95 | 35 | 89 |
| 2 players, 2 h, at most 45 evenings | 87 | 43 | 87 |
| 4 players, 3 h, at most 40 evenings | 99 | 60 | 97 |
| 8 players, 4 h, at most 21 evenings | 100 | 100 | 100 |

Groups of middle skill win 99 or 100 campaigns with each number.

## Checks

- `python3 -m unittest discover -s tools -p 'test_*.py'`: 52 tests pass, 38 of them for this tool.
- The five rows of the server come out: the same result and the same defence.
- The old variants give the same results as before in 48 campaigns.

No screenshots: the change is not visible.

## Known limits

- The main agent decided the number 1500 from this simulation only. Players have not tested it.
- The server had 900 rounds at b71cc79. It needs the same change.
- The simulation does not know the health of each person, the bodies near a player and morale.
