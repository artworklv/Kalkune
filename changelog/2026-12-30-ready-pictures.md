# The game does not stop any more when the bodies of the zombies come

Date: 2026-12-30.

## The fault

The bodies of the zombies come after the join. Then the engine unpacked their pictures on the thread of the game, and single frames took 60 to 400 ms.

A picture of 2048 px needed 100 ms in one frame. All pictures of a visit together needed 3 s.

## What changes

A worker now makes the pictures ready for the graphics card (`web/src/basis.js`). It uses the same transcoder as the engine (Basis Universal, from three.js r188, Apache 2.0). The game only gives the bytes to the card, which takes less than 1 ms for most of them.

This is for the yard, the town, the guns, the vehicles, the trees and the zombies. The pictures of the players stay as they were: they are small and need 1 ms each. The tiles of the town have no pictures of their own.

The page loads 0.5 MB more, the transcoder (0.2 MB with gzip). The store keeps it.

## Checks

Linux, without a server, the player stands still. Frames over 34 ms after the first picture, while the last five bodies come:

| | Before, two visits | Now, two visits |
| --- | --- | --- |
| Number | 22 and 25 | 0 and 0 |
| Longest | 406 and 155 ms | below 34 ms |

- Stills of trees, walls, garages, a road and a face look the same as before.
- `web/test/basis.test.mjs`: each picture has all mip levels in the format of the card. A picture that the worker cannot read stays as it is, and the engine reads it.
- Not measured on a Mac.
