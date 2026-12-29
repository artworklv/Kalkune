# The simulation of the war

`tools/war_sim.py` calculates the war for the 29 sectors as numbers. It uses Python 3 and its standard library only.
It is a simulation. It is no measurement in the game.

## Run it

```sh
tools/war_sim.py all                        # all studies, 100 seeds
tools/war_sim.py empty --seeds 20           # one study: tables, empty, campaign or proposal
python3 tools/test_war_sim.py               # tools/check.sh runs it too
```

The output is `build/war/results.json` for programs and `build/war/results.md` for people. `--out` selects another
directory, and `--jobs` sets the number of processes. The number of processes does not change the result.

| Study | Contents |
| --- | --- |
| `tables` | The tables of issue #92 again. Each cell shows the value of the issue and the value of the tool. |
| `empty` | An empty server for 8 to 240 h, with armed and with bare sectors. |
| `proposal` | The rules for a campaign that a small group can finish, each rule removed alone, and ways round the rules. |
| `campaign` | Evenings of 1 to 20 players for 14 days, or 7 days without a break. Other skills, no turrets, supply routes. |

## Rules and data

- `data/war.json` has the constants of the rules. The tool reads it at each start. The server uses a byte-equal copy of this file (#114).
- The sections `assault`, `burrows`, `capture`, `pay`, `live` and `guards` are for the server. The simulation ignores them.
- The sectors come from `data/sectors.json` (#105).
- The section `proposal` has new rules that are not approved. No other variant uses them, and the old values stay in the other sections.
- `PLAYERS` and `SKILLS` in the tool are the model of the players. No issue defines it. It follows the first table of #92, so an agreement with that table is no proof.
- `ASSUMPTIONS` in the tool names each rule that the issues do not define. The tool prints this list with each result.

## Variants

| Variant | Rule of issue #156 |
| --- | --- |
| `current` | The rules of #106, #113 and #144. |
| `levels` | A sector has a defence level. Above level 2 a defeat takes one level and not the land. |
| `clock` | The gap between assaults grows with the hours of the absence. |
| `both` | The two rules together. |
| `proposal` | The section `proposal` of `data/war.json`, without levels and clock. |

In the study `proposal`, a squad leaves an attempt when another place falls without help. In the other studies it finishes the attempt first.
The option `routes` adds the supply routes of #157. All variants use the same seeds. The war and the players have separate random numbers.

## The rules of the proposal

| Key | Rule |
| --- | --- |
| `two_clocks` | The clock of the evening runs only while somebody plays. The clock of the night runs only while nobody plays. A visit of 30 min or more (`empty.visit_s`) gives a new grace. The grace is as long as the visit, at most 60 min. |
| `keep_h` | A place is safe when it was free for 20 h without a fight and with a road to Home over free places. Without the road it is not safe, and its time stands still. A loss sets the time to 0. Nothing attacks safe land while nobody plays. |
| `calm_safe_land` | Safe land does not make the attacks faster. |
| `night_gap_min` | The gap between attacks on an empty server, by the size of the group. |
| `group_days` | The group is the largest one of these days. Players count as a group after 10 min together. |
| `final_safe` | The final operation opens at this number of safe places and a road from Home to a gate. |
| `f_base` | Replaces `front.f.base`. A larger value gives more attacks in the evening. |
| `send` | Replaces `front.send` and `front.gate_send_empty`: the part of its strength that a held place sends. |

## The rounds of the squads (#131)

The proposal also has the rule of the server for the rounds of a squad. `SQUAD` in the tool has its numbers.

- A squad has 1500 rounds and uses 20 for each zombie that it kills. The rounds of the turrets are separate.
- Without rounds, its sector loses 1.5 times as much in each step of a fight.
- A free sector gets 20 rounds back in each step without a fight.

The old variants and the tables of #92 do not have this rule.

## Checks of later rules

These keys of a variant are off in the studies, except where a line names them.

| Key | Rule |
| --- | --- |
| `weak_first` | A visit after 2 h without players makes the place that fell last weak: strength 25 or less. This comes at most once in 8 h (#113). |
| `stock` | The spare boxes that the players pay for each evening. `NIGHT` has 0, because the server cannot sell them yet (#157). |
| `longer` | An attempt and a defence with players take so many minutes more (#185). |
| `boss` | `[less chance, more minutes]` for each boss that an attempt has more than before (#192). `BOSSES` has the chances of the issue. Two bosses count as 1.44 and three as 1.8, as their health. |

`longer` and `boss` are assumptions about players. They are no measurement.

## The data of the live fights (#114)

`capture.hold` and `assault.base` of `data/war.json` change the chances of the players. The numbers in `PLAYERS["ref"]` are the data that the
chances of `win` and `takes` stand for.

- x times the zombies of stage 4 give x² times the odds to lose an attempt (`hold_power`). This is an assumption: no war with people measured it.
- A live assault has the attackers of the numbers times its zombies against those of the reference. This holds only while players are there.
- `assault.base` is a table by the number of players at the sector. The players of the simulation go in groups of at most four, so it never uses the row for eight players.

## The commander of the horde

The variant `led` uses the commander by rules (#145 to #147). The class `Led` follows the code of the server, and `data/commanders.json` is a byte-equal copy of its file. `who` selects one of the four for the whole war.
`ACCEPTED` has all accepted rules together, with the assumptions for #185 and #192. Use it as the base for a comparison.

`CAMPAIGN` adds the commander and the final operation of the server (#162) to `ACCEPTED`:

| Key | Rule |
| --- | --- |
| `final_open` | The operation opens once. After that only its gate has to be free, and the players take this gate back first. |
| `final_level` | It takes the time and has the chance of an attempt at a sector of this level. |
| `gate_rank` | 1 = the second nearest free gate with a road. |
| `last_gate` | This gate does not come. |

The class does not know the memory of turrets and cars. A cut road costs force and has no other effect.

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
