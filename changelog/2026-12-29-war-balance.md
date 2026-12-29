# The balance of the live fights

Date: 2026-12-29. Issue: [114](https://github.com/edgarMeinart/Kalkune/issues/114).

## What changes

- Stage 4 of an attempt, the counter attack, has 25 % less zombies in each sector: `capture.hold` is [12, 3], before [16, 4].
- A live assault starts with a later wave: `assault.base` is 6, before 3. The largest one has 202 parts of zombies and not 142 for one player, before the factor of the large horde. The smallest assaults do not change, so the first fight of a new player stays the same.
- The two values are in `data/war.json`. The server has the same file. A running war goes on.

## Result of the simulation

100 wars for each row, players of middle skill, 29 sectors to the victory. The simulation wins all wars before and after.

| Players | Hours of play to the victory | Attempts won | Defences held with players |
|---|---|---|---|
| 1 | 25.6 → 21.6 | 65 % → 77 % | 95 % → 89 % |
| 2 | 20.5 → 18.3 | 69 % → 80 % | 96 % → 89 % |
| 4 | 21.4 → 18.4 | 72 % → 82 % | 95 % → 95 % |
| 8 | 12.4 → 9.6 | 72 % → 81 % | 100 % → 99 % |

The target is 75 % to 90 % for both shares. Attempts are in it for middle and high skill. Players of low skill win 68 % to 72 %. Defences of four and eight players stay too easy. `assault.base` cannot be larger than 6, because the siege has no wave after wave 10.

The chances of the players in the simulation are assumptions. No war with people measured them.

## Files

- `data/war.json`: the two values, and the values of the server that this copy did not have yet.
- `tools/war_sim.py`: the two values change the chances of the players. `tools/test_war_sim.py`: tests of it.
