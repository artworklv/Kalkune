# The simulation of the war

`tools/war_sim.py` calculates the war for the 29 sectors as numbers. It uses Python 3 and its standard library only.
It is a simulation. It is no measurement in the game.

## Run it

```sh
tools/war_sim.py all                        # all studies, 100 seeds
tools/war_sim.py empty --seeds 20           # one study: tables, empty or campaign
python3 -m unittest discover -s tools -p 'test_*.py'
```

The output is `build/war/results.json` for programs and `build/war/results.md` for people. `--out` selects another
directory, and `--jobs` sets the number of processes. The number of processes does not change the result.

| Study | Contents |
| --- | --- |
| `tables` | The tables of issue #92 again. Each cell shows the value of the issue and the value of the tool. |
| `empty` | An empty server for 8 to 240 h, with armed and with bare sectors. |
| `campaign` | Evenings of 1 to 20 players for 14 days, or 7 days without a break. Other skills, no turrets, supply routes. |

## Rules and data

- `data/war.json` has the constants of the rules and the 29 sectors. The tool reads it at each start. The server uses a byte-equal copy of this file (#114).
- The sections `assault` and `burrows` are for the live fights of the server (#115, #116). The simulation ignores them.
- The sectors are a copy of the table in issue #105. When `data/sectors.json` of the server changes, change this copy too.
- `PLAYERS` and `SKILLS` in the tool are the model of the players. No issue defines it. It follows the first table of #92, so an agreement with that table is no proof.
- `ASSUMPTIONS` in the tool names each rule that the issues do not define. The tool prints this list with each result.

## Variants

| Variant | Rule of issue #156 |
| --- | --- |
| `current` | The rules of #106, #113 and #144. |
| `levels` | A sector has a defence level. Above level 2 a defeat takes one level and not the land. |
| `clock` | The gap between assaults grows with the hours of the absence. |
| `both` | The two rules together. |

The option `routes` adds the supply routes of #157. All variants use the same seeds. The war and the players have separate random numbers.

## State

One step is 20 s. The class `War` has the full state. `save()` writes it as text and `restore()` reads it.
A run with a restart gives the same result as a run without one. The random state is one number of 64 bits (SplitMix64).

## Words in the results

| Word | Meaning |
| --- | --- |
| Armed | The players gave the sector D 100 and 2 turrets with 2 spare boxes before they left. |
| Bare front | A front sector outside ring 1 that the players did not arm. |
| `away` | The sector fell while nobody played. |
| `busy` | All squads were in an attempt to free land. |
| `second` | The squad was in another fight at the same time. |
| `fought` | The squad was there and lost the fight. |
| Unavoidable | `second`, or an armed sector that fell while nobody played. |
| Lead back | The players have as many sectors as at the end of the last evening. |
| Horde stopped | In half of the runs or more, nothing falls between hour 24 and hour 72. |
