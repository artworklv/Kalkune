# A first visit is 6 seconds shorter

Date: 2026-12-30.

## The fault

A first visit was 5 s longer than in the morning. The graphics card had to prepare 48 more programs before the first picture. Before, they were made in the middle of the game, and the picture stopped for up to 1.4 s.

They must stay in the loading. So we looked why a program costs so much. The page itself has almost no part in it. With NVIDIA nearly all of the work is in one thread of the browser, and this thread had three needless loads:

- While the page built the world, it gave the next program too late. So the thread waited.
- Each material had the tables of all 30 zones of the lamps in its own code.
- 30 programs were there twice. For some of them the reason was one space at the end of a line that the engine writes.

## What changes

- The queue of the programs gives as much work as the page was away, up to 0.4 s (`web/src/shaders.js`).
- The zones of the lamps are numbers in a texture. A square of the ground knows its zones, so a pixel does not test 22 boxes (`zoneTable` in `web/src/lamps.js`).
- The depth and the shadow of a material are one program also when the engine writes the space (`web/src/passes.js`).
- The leaves of the doors in the town have the program of the walls (`leaf` in `town.gdshaderinc`).

No program moves from the loading into the game.

## Checks

Linux, NVIDIA, Chrome, nothing else on the computer, the versions in turn:

| | Before | Now |
| --- | --- | --- |
| First visit, small window | 28.5 and 28.1 s | 22.4 and 22.5 s |
| First visit, large window | 29.7 s | 24.1 s |
| Third visit with a full cache | 27.3 and 27.1 s | 24.7 and 25.2 s |
| Programs that the loading waits for | 170 | 147 |
| The longest time that the tab stands, after the start | 1.5 and 1.3 s | 1.2 and 1.3 s |

- In the morning the first visit was 23.8 and 23.3 s.
- The picture is the same. We compared 46 views with a fixed camera: rooms, stairs, yards and streets, with all lamps by night, and by day. In 43 of them the difference is as small as between two visits of the old version. In 3 of them a door had moved a little.
- The colours of the quarter at Jubilejas iela need 3.3 ms in place of 3.5 ms by night. In a flat the time is the same.
- `web/test/lamps.test.mjs`: 40,000 points have the same zone with the squares as without them.
- We have no number from a Mac yet. Fewer programs and less code help there too, but the new rule of the queue is for OpenGL only.
