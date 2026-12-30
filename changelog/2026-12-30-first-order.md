# A new friend sees the yard 9 seconds earlier, and no zombie is invisible

Date: 2026-12-30.

## The fault

A first visit took nearly all files before it showed a picture. It also took guns that he does not hold, all bodies and the pictures of the earth in a crater. With 20 Mbit/s each 2.5 MB is a second.

The zombies came last of all, after the join. So a new player stood in the yard for up to 17 s, and the zombies near him were invisible.

## What changes

- The first picture waits only for what it shows: the yard, the town, the guns that each player has, and the first sounds. If he has the look of a woman, the bodies of the women come first too.
- All else stands in one line (`game/core/files.gd`). It begins while the graphics card gets its programs, because the line of the player is free then.
- The page joins the server when it has the sounds of the guns, the first zombies, all bodies, all guns and the vehicles. Until then he sees the yard and the sign of the link.
- The other bodies of zombies come after that. Until a kind has its own body, it has one of the first ones.
- The earth of the craters comes last, one picture in a frame, and never in a fight.
- The sounds of the first picture have a pack of their own (`tools/sounds.mjs`).

## Checks

Linux, a private server, a page without a kept file. The numbers are seconds from the moment when he opens the page. There are two visits of each version, if the table does not say another number.

| Host of 20 Mbit/s | Before | Now |
| --- | --- | --- |
| First picture | 53.2 and 54.2 | 42.6 and 42.8 |
| In the game with others | 61.5 and 61.4 | 54.3 and 54.8 |
| The zombies are visible | 78.7 (one visit) | 56.6 and 56.9 |

| Without a limit | Before | Now |
| --- | --- | --- |
| First picture | 21.9 and 21.9 | 22.8 and 21.7 |
| In the game with others | 28.1 and 28.5 | 29.8 and 27.9 |
| The zombies are visible | 33.9 and 34.7 | 32.2 and 30.3 |

So a visit after the first one, with the files of the store, does not get slower.

- Long frames: the parts that stop the picture (BTR, gear, far city: 150 to 350 ms) are over before the join. The other bodies of the zombies still have single frames of 60 to 170 ms, as before.
- The pictures of the earth had one frame of 131 ms, now none is above 60 ms.
- `game/tests/test_files.gd`: the order of the line, the join that waits, and the rest in a fight.
- Stills: the yard while he waits, the first moment in the game, a crater, and a player with the look of a woman.
