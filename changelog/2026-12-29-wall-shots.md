# A wall stops bullets, and a fast car breaks it

Date: 2026-12-29. Pull request: not open yet. Issue: [#127](https://github.com/edgarMeinart/Kalkune/issues/127), a part of [#94](https://github.com/edgarMeinart/Kalkune/issues/94).

## What changes for the player

A round that hits the sacks makes a dull sound, a small jet of sand and a dark hole in the cloth. There is no spark, no ricochet and no stone chip.

![Holes of an AK-74M in the sacks](img/2026-12-29-wall-shots/holes.webp)

- **A whole wall stops each gun that a person carries.** Each hit takes 0.1 of the damage of the round from the wall.
- **A worn wall is no safe place.** The SVD and the PKP go through at half of the health and below, with armour-piercing rounds from three quarters down. A round that goes through loses half of its damage and 40 % of its speed. Sand flies out behind the wall too.
- **The heavy gun of the BTR goes through each wall.**
- **A car breaks through when it is fast enough.** A Moskvich needs 31 km/h for a straight piece and 19 km/h for a low one. It goes on, but slower. Below this speed the wall stops it.
- **Hand grenades** do not bounce well on sacks.

![A Moskvich goes through the wall](img/2026-12-29-wall-shots/car.webp)

## How it works

- The page of the shooter sends the pieces that the round met in `land.b`, at most 3. The server computes the damage, and it also looks for the walls by itself.
- The page of the driver sends `bcar` with the piece and the speed. The wall is a heap at once on this page, and the server answers with the health for all.
- The energy that a wall takes from a car falls with its health, as for a fence.
- The depth of a round in sand is the field `sand` of `arsenal.json`, the same file as on the server.

## Measurements

On a private server of milestone 2, with real keys and a wall of the strongpoint of Home:

| Item | Result |
| --- | --- |
| 7 rounds of the AK-74M at a piece with 240 health | 229 |
| A Moskvich at 41 km/h at this piece | the piece is a heap, the car goes on |

## Differences from the issue

- The sounds are sounds that the game has: the soft bounce of a grenade and running soil, not new takes.
- The holes stay when the sacks behind them fall. The next change ([#128](https://github.com/edgarMeinart/Kalkune/issues/128)) takes them away.

## Checks

- `game/tests/test_works.gd`: each gun at a piece with five values of health. The gun of the BTR, a car and a BTR too.
- `tools/squads.mjs --shots` plays the rounds and the car on a private server. We looked at each picture.
- We did not measure on a Mac, and we did not look at the car from a second page.
