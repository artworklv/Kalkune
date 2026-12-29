# Turrets on held land

Date: 2026-12-29. Pull request: not open yet. Issue: [#222](https://github.com/edgarMeinart/Kalkune/issues/222), for the page.

## What changes for the player

You can put a turret on the land that the dead hold. It helps a player who fights alone.

- **Place.** All sectors are good now. The outline refuses a place that is nearer than 3 m to a hole. On held land it tells you when the turret fires.
- **Targets.** On held land the turret also fires at the dead who sleep, stand or walk and did not notice anybody. Those that hunt come first.
- **Noise.** The dead hear each burst and come to the turret.
- **Distance.** The turret fires while a player is nearer than 300 m.
- **Loss.** When a turret of yours breaks and you are far away, the radio tells you its name and the sector.

## How it works

- The page follows three numbers of the server: `hole_r`, `alone_r` and `target.calm`. A server without them keeps the old rules, and the page asks nothing new of it.
- Only a turret in a sector that is held or contested has the quiet dead as targets.

## Measurements

The files of the published page with a private server, at the railway sidings.

| Item | Result |
| --- | --- |
| The first target | a zombie that slept and lay on the ground |
| Zombies that fell with 130 rounds | 21 |
| The pick up from held land | the turret is in the stock with its 20 rounds |

## Files

`game/turrets/turret_eyes.gd`, `game/turrets/turret_plan.gd`, `game/turrets/turrets.gd`, `game/menu/lang/turret.json`, `tools/turrets_play.mjs`.
