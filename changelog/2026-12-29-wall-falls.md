# A damaged wall falls apart in steps

Date: 2026-12-29. Pull request: not open yet. Issue: [#128](https://github.com/edgarMeinart/Kalkune/issues/128), a part of [#94](https://github.com/edgarMeinart/Kalkune/issues/94).

## What changes for the player

You see how good a wall still is, without a bar over it.

![A torn top row, two rows fall, a stump, a blast](img/2026-12-29-wall-falls/steps.webp)

- **Tears.** Each 10 health cost a sack. A sack of the top row goes half empty, and sand runs out of it for 4 s.
- **Half.** The upper rows slip and tumble to the side of the blow. Five sacks stay on the ground.
- **Stump.** Two rows and seven sacks on the ground stay. A walking person steps over it.
- **Heap.** All of it fell. The heap goes into the ground after 10 minutes.
- **A strong blast.** One blow that takes more than 60 % throws the sacks up to 3 m away, in much dust.
- The holes of bullets go with the sacks that fall.
- A repair puts the rows back in the reverse order.

## How it works

- Only the health and the direction of the blow come from the server. Each page computes the places of the sacks from the number of the piece, so all pages see nearly the same heap.
- A sack flies on a curve, with one low bounce. It comes to rest exactly where the wall draws it then. It is a picture only: the body of the wall changes at once.
- The sacks in the air have the mesh and the material of the walls. They need no new render pipeline.
- Who comes later sees the sacks lie, without the fall.

## Measurements

| Item | Result |
| --- | --- |
| 6 pieces that burst at once, in Godot without a picture | 35 sacks in the air, the longest step 2.2 ms |
| Limit of sacks in the air on a page | 40 |

## Differences from the issue

- No mound of sand grows at the stump. The half empty sacks make the heap.
- A sack that falls pushes nobody. It has no body, so nobody can stick in it.
- The sounds are sounds that the game has, not new takes. We chose them by their names and did not hear them in the game.
- The first strong blow decides the side of the heap. Who comes later knows only the last blow, so his heap can lie on the other side.

## Checks

- `game/tests/test_works.gd`: less health never adds a sack, for each kind and each 5 health. The sacks end at their places on a slope of 11 degrees.
- `tools/squads.mjs --fall` makes the pictures at a tenth of the speed. We looked at each of them.
- We did not measure on a Mac, and no group of people put pictures of walls in order.
