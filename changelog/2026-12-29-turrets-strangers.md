# Turrets that guard against strangers

Date: 2026-12-29. Pull request: not open yet. Issues: [#143](https://github.com/edgarMeinart/Kalkune/issues/143) and a part of [#142](https://github.com/edgarMeinart/Kalkune/issues/142), both for the page.

## What changes for the player

A turret has two new targets in its menu: **Players** and **Both**. Then it fires at strangers. Only an owner whose name has a code word can choose them.

- **Warning.** The turret aims at you for 1.5 s before its first burst. You hear tones that get faster and higher. A line of dashes runs from the barrel to you. An arrow shows the direction, and a sign says "Turret of Anna" with the seconds.
- **No colour is necessary.** The ring at the arrow empties. At the first burst the sign turns from dark to light, and the seconds become the word "FIRES!".
- **Go out of its sight** and it stops.

![The warning and the fire for the stranger, the line for the owner, the end](img/2026-12-29-turrets-strangers/warning.webp)

- **Friends.** The menu has a list of at most 16 friends. Write a name, or click a player who is in the game.
- **Places without fire at players.** They are 90 m round house 16 and 40 m round a dealer. The menu and the outline say so in words.
- **Truce.** While the dead attack a sector, and for 60 s after it, no turret there fires at a player.
- **Map.** A turret that fires at strangers has a sign with a stroke on the map, for all within 150 m. Its lamp gives three short lights.

![The menu, the friends, the outline near house 16](img/2026-12-29-turrets-strangers/menu.webp)

- **Blows.** A turret leans away from the zombie that strikes it, at the moment when the arm touches it. It falls to the same side.

![A Brute breaks a turret, six times slower](img/2026-12-29-turrets-strangers/brute.webp)

## How it works

- The page of the stranger says that the turret sees him, because the server has no walls. So a changed page can protect only its own player.
- The server has the clock of the warning, the friends, the places and the damage.
- The page that moves a zombie shows its blow at once. Before, the blow came after the way to the server and back.
- A zombie that stood at a corner of a turret did not always hit it. The ray of its sight ended at the turret itself.
- The smoke of a wreck uses the material of the bullet marks, which each frame draws. The line of the warning uses the streak of a tracer.
- A server without this part gets no message about it, and the menu shows the two old targets.

## Measurements

Two pages on one computer with real keys, on a private server.

| Item | Result |
| --- | --- |
| From the warning to the first burst, two runs | 1.52 and 1.59 s |
| From the warning to the first wound, two runs | 1.60 and 1.59 s |
| Warnings in the first 10 s of life | 0 |
| Warnings for a friend in the arc | 0 |
| From the end of the link of the owner to the mode "zombies" | 30 s |
| Render pipelines that turrets and a wreck add, before | 1 to 2 |
| Render pipelines that turrets and a wreck add, now | 0 at five places |
| From the contact of the arm to the lean of the mount | the same frame |
| Script of the module, 4 turrets | 0.06 ms for a frame |

The server keeps a player whose link broke for 30 s, and for this time the owner counts as there.

## Files

`game/turrets/turret_warn.gd`, `game/turrets/turret_smoke.gd`, `game/turrets/smoke.webp`, `game/hud/turret_aims.gd`, the other files of `game/turrets/`, `game/players/players.gd`, `game/works/builder.gd`, `game/map/world_map.gd`, `game/zombies/brain.gd`, `tools/turret_smoke.py`, `tools/turrets.mjs`, `tools/turrets_play.mjs`, `tools/pipelines.mjs`.
