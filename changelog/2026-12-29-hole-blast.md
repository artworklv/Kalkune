# C4 and grenades in a hole of the dead

Date: 2026-12-29. Issue [221](https://github.com/edgarMeinart/Kalkune/issues/221).

## What changes for the player

- Take C4, look into an open hole and click. From 5 m the charge flies in, and nobody sees it any more. A charge on the edge counts too.
- The blast is under the ground. You hear a deep, dull blow and see fire only down in the hole. Then earth, mud and stones shoot straight up, about 15 m high, and rain down. Dust stays for some seconds.
- The hole closes, also when it is the last one. The crater is less than half as wide as after a blast on the surface.
- A grenade that comes over the mouth of a hole rolls down out of sight. One grenade damages the hole: its edge falls in, it smokes, and the dead come more slowly for 20 s.
- The second grenade closes the hole. Loose earth stays there as long as the old holes of a fight stay.
- Nothing repairs a damaged hole.
- Zombies that are still in the hole die, also one that shows only its hand.
- A closed hole counts for a sector as before.

## What is different from before

One grenade within 1.5 m of a hole closed it. Now each hole needs two, also when they lie beside it.

![C4 in a hole, 15 m away](img/2026-12-29-hole-blast/c4.webp)
![C4 in a hole in an assault](img/2026-12-29-hole-blast/play.webp)
![One grenade in a hole](img/2026-12-29-hole-blast/grenade.webp)

## How it works

- The server decides from the place of the charge and counts the grenades. New fields are `deep` in `blast` and `gblast`, and `d` and `x` in `burrow`. `welcome` has them too. Protocol 18 stays.
- An old page shows the C4 as a blast on the ground with the small crater. It does not show the damage.
- The column uses the particles, the dust and the stones that the game had. There is no new shader and no new material.

## Limits

- At night without a lamp only the fire in the hole shows, and the column is dark.
- A boss in its hole does not die at once from a blast.
