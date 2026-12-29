# The last pass of a frame is cheaper

Date: 2026-12-28. Pull request: [#87](https://github.com/edgarMeinart/Kalkune/pull/87). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes for the player

A frame needs 0.6 to 2 ms less on a Mac. The picture is the same.

## How it works

- The ambient occlusion of the engine reads the depth at 12 places round each pixel. Now a pixel reads 6 of them, the pixel beside it the other 6, and the 4 pixels of a square share their result. A pixel at an edge keeps its own result, so the wall behind an edge does not change it. `web/src/post.js` changes the text of the shader. When the text is not the one of Godot 4.7, the shader stays as it is.
- After the last pass the engine copied the depth of the picture for things that are drawn over it. This game draws no such things, so `web/src/shaders.js` leaves this copy out.

## Measurement

Mac with an M1 Pro, Chrome 159, window 1728 x 1000 at pixel ratio 2, nothing else on the Mac. Medians of 100 frames in ms, after a warm-up page, in the order before, now, old, old, now, before. Each page was at each place 2 times.

| Place | Before (with pull request 86) | Now | Old game |
| --- | --- | --- | --- |
| Flat at night | 19.0 18.8 18.9 18.9 | **17.7 17.7 17.6 17.5** | 18.6 17.6 16.9 16.8 |
| Stairs at night | 23.5 23.0 23.9 23.6 | **21.3 21.4 21.4 21.4** | 28.0 28.4 27.0 27.3 |
| Yard at noon | 22.1 21.7 21.5 21.7 | **21.0 21.0 21.1 21.0** | 24.6 24.3 23.9 23.3 |
| Yard at night | 39.6 34.1 35.1 39.9 | 38.1 37.5 37.5 38.7 | 38.4 37.6 38.0 38.2 |

The yard at night is 34 or 40 ms with the same build. The cause is not known, so its numbers say nothing about this change.

## What a player gets

The tables of this day are without the limit of the display. With the limit of 60 pictures in a second, a frame that is a little too late waits for the next picture. So the time jumps between 16.7, 33.3 and 50 ms. This is the first page of a fresh browser, with 2 browsers for each build. All values of a cell were the same.

| Place | Before pull request 85 | Now (85, 86 and this one) | Old game |
| --- | --- | --- | --- |
| Flat at night | 33.3 | **16.7** | 16.7 |
| Stairs at night | 33.3 | **16.7** | 33.3 |
| Yard at night | 50.0 | **33.3** | 33.3 |
| Yard at noon | 33.3 | **16.7** | 16.7 |

A display with 120 Hz was not measured.

## Checks

- 12 places in two builds on Linux: only leaves, grass and the own gun differ (`-scale 12.5 %`, mean 0.3 to 2.2 of 255).
- `web/test/post.test.mjs`: only the level that the game uses changes, and another text stays as it is.

## Pictures

A corner of a flat at night and a balcony at noon, 3 times larger. Left: before. Right: now.

![pairs](img/2026-12-28-shared-occlusion/pairs.webp)
