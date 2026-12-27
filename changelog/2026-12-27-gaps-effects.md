# Arcs, vests, panes and bodies

Date: 2026-12-27. Pull request: [#68](https://github.com/edgarMeinart/Kalkune/pull/68). Part of [#38](https://github.com/edgarMeinart/Kalkune/issues/38).

| Case | Before | Now |
| --- | --- | --- |
| A shot lamp | a flash of 0.07 s | an electric arc for 0.6 s, with sparks and shards |
| A shot meter | a flash of 0.07 s | an electric arc for 1.6 s, with sparks and shards |
| A hit on a vest | the picture of a hit on metal | the picture and the dust of a vest |
| Blood | the same for each gun | its size comes from the gun |
| A pane that a blast breaks | the shards always fly to the same side | the shards fly away from the blast, and some glass stays in the frame |
| The last body of a horde | stays in the picture and does not move | goes away |
| A hit on a zombie | no sound for the player who shoots | the sound of the hit |
| The own C4 | no effect on the ears | the ears ring |
| A death while the player aims | 5 s of a zoomed flight | the normal field of view |
| The torch on the chest | off after a death | stays on |
| Bullet marks | stay after the map is restored | go away with the damage |
| Soft furniture | dust of plaster | dust of cloth |

## Cause

The functions for the arc and for the vest were in `game/fx/fx.gd`, but no code called them. For the last body: the module stopped its work when no zombie was left, before it wrote the empty list to the picture.

## Files

`game/lamps/lamps.gd`, `game/territory/houses.gd`, `game/players/players.gd`, `game/zombies/`, `game/weapons/weapons.gd`, `game/plants/plants.gd`.

## Checks

Modules `lamps` (181), `players` (110), `zombies` (122) and `weapons` (1028): all tests passed. New tests: the arc and the end of the last body.
