# The page makes less garbage in each frame

Date: 2026-12-30.

## The fault

The page made about 630 KB of short-lived memory in each frame. At 60 frames in a second that is 38 MB. The browser collected it all the time, and the heap went up and down by hundreds of MB. Most of it came from our own layer over WebGL: it runs up to 30 000 times in a frame, and each call made an array for its arguments. The test for hidden houses made arrays for each house too.

## What changes

- The layer (`web/src/shaders.js`, `web/src/glState.js`) takes its arguments one by one and makes no array.
- The test for hidden houses (`web/src/occlusion.js`) writes into arrays that it keeps.

## Checks

A fight from the BTR against 40 zombies at house 16, one run of each version. The computer has Linux and an NVIDIA card, 1280 x 720, and a profiler of the memory runs too.

| | Before | Now |
| --- | --- | --- |
| Memory for each frame | 630 KB | 116 KB |
| Collections of more than 15 MB in 30 s | 33 | 7 |
| Work of the page for a frame | 16.7 ms | 14.6 ms |
| Frames longer than 25 ms | 7.6 % | 1.6 % |

- The old and the new test for hidden houses gave the same answers in 3000 frames with 400 boxes.
- We have no number from a Mac yet.
