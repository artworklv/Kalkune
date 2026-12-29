# Light for the work at a wall, fewer words at the squad, guards that look to the front

Date: 2026-12-29. Four things from a visit to the live page.

## What changes for the player

- At night the lamp on your chest goes on by itself while you hold the outline of a wall, lay sacks or repair. It goes off 1.5 s after the work. A lamp that you switched on stays on. If you press the key of the lamp during the work, it goes off and stays off.
- "Too far" at a wall shows only while you build. In the middle of the view there is at most one hint about people and one about the work. Names are smaller, fade between 12 and 18 m, and give way to other words.
- The hints have a stronger dark edge, and the key is dark inside: you can read them on a white door in the light of the torch.
- The people of a squad look to the front in a calm time, and one of them has his gun ready. At the first sign of the dead all of them take their guns and turn to it.

## The cause of the last point

The server does not turn a person back after his last round, so he stayed with his back to the wall. The page turns him now (`_looks_to()` in `game/folk/survivor.gd`). An order to watch a side goes before the front. A sign is a zombie within 45 m of the crate, an announced raid when you are within 60 m, a crack in the ground, or a fight at the strongpoint (`_sign()` in `game/folk/squads.gd`).

## Changed files

`game/weapons/weapons.gd` (`work_light()`), `game/works/builder.gd`, `game/hud/hud.gd` (`middle()`), `game/hud/glyphs.gd`, `game/hud/pict.gd`, `game/folk/squads.gd` (`part_tags()`), `game/folk/orders.gd`, `game/folk/survivor.gd`, `game/folk/folk.gd`, `game/main.gd`. The server and the protocol are the same.

## Checks

- New tests for the lamp, the hint "Too far", the names and the guards. The suites of the change pass.
- The web build with a private server, by day and night, before and after from the same places. For the guards a script stopped the server, set two people with their backs to the wall and announced a raid.
- `tools/pipelines.mjs` with a graphics card: at most 90 pipelines in a view (Jubilejas, 23 h). The limit is 90. The change has no new shader and no new material.

## Limits

- The dead see a player with a lamp from farther away, and this lamp counts too.
- Each page turns the guards by itself. Two players can see a guard look to different zombies.

## Pictures

The outline and the sacks at night, before and after, and the sacks by day:

![Outline before](img/2026-12-29-squad-look/outline-before.webp)
![Outline after](img/2026-12-29-squad-look/outline-after.webp)
![Sacks before](img/2026-12-29-squad-look/sacks-before.webp)
![Sacks after](img/2026-12-29-squad-look/sacks-after.webp)
![Sacks by day](img/2026-12-29-squad-look/sacks-day.webp)

The hint at a pale door in the light of the torch, before and after, and by day:

![Door before](img/2026-12-29-squad-look/door-before.webp)
![Door after](img/2026-12-29-squad-look/door-after.webp)
![Door by day](img/2026-12-29-squad-look/door-day.webp)

The squad when a raid is announced at night, and in a calm time by day, before and after:

![Raid before](img/2026-12-29-squad-look/guards-night-raid-before.webp)
![Raid after](img/2026-12-29-squad-look/guards-night-raid-after.webp)
![Calm before](img/2026-12-29-squad-look/guards-day-calm-before.webp)
![Calm after](img/2026-12-29-squad-look/guards-day-calm-after.webp)
