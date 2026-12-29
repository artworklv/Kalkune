# Fewer render pipelines: up to 10 ms less in a frame on a Mac

Date: 2026-12-29. Pull request: [PRNUM](https://github.com/edgarMeinart/Kalkune/pull/PRNUM). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- The game runs faster in Chrome on a Mac at the places of the war. The picture stays the same.
- The first visit has fewer programs to compile: `programs.bin` has 175, before 208.

## Cause

A render pipeline is one program with one form of the vertices, one blending, one colour mask and one format of the target. Chrome on a Mac translates WebGL to Metal with ANGLE. ANGLE has a list of the pipelines for each WebGL context. When the list has 96 pipelines, ANGLE removes all but the 64 that it used last.

A frame uses its pipelines in the same order as the frame before. So a view with more than 96 pipelines finds none of them in the list, and ANGLE makes all of them again in each frame. The views of the war needed 103 to 128.

We found this in a sample of the graphics process of Chrome, in the source of ANGLE (branch 8154, the version of the owner is 159.0.8154.113), and in a count of the calls of the page. A test on one page confirms it. We removed 50 of 4400 draw calls. With 50 draw calls of rare pipelines a frame was 9 to 10 ms shorter. With 50 draw calls of common pipelines nothing changed.

## Repair

- Materials that do not move their vertices and have no holes share one program for the depth (`plainDepth` in `web/src/passes.js`). The engine declares `invariant gl_Position`, so the depth is equal to the last bit.
- A material without light has no depth draw call. Its colours write the depth.
- A material with one side and one with two sides have the same program.
- The vehicles, the standard materials and the bodies have uniforms in place of `#define`.
- All meshes of the site have one form of the vertices. All parts of the tiles have one form of the instances.
- The minimap has the format of the screen when it shows the ground.
- `tools/pipelines.mjs` counts the pipelines at the 5 worst places over a turn of 360 degrees, and fails above 94. It needs no Mac. It is not in `tools/check.sh`, because it needs a browser, the web build and the tiles.

## Count

The most pipelines in a view:

| Place | Before | After |
| --- | --- | --- |
| House 16, breach 1, noon, a full turn | 127 | 94 |
| Manor, noon, a full turn | 106 | 80 |
| House 16 in an assault with 13 zombies and 3 far battles | 128 | 105 |

In the assault, 253 of 290 views were over 96 before, and 19 of 349 are now. A frame made 186 pipelines before (median), and makes 0.5 now. The views that are left over the limit come next.

## Measurement

Mac with an M1 Pro, Chrome with Metal, 2160 x 1350 pixels, no limit of 60 Hz, dynamic resolution off. 3 pages of each build in turn. Median time of a frame in ms:

| Place | Before | After |
| --- | --- | --- |
| Manor, strongpoint | 35.2 | 28.7 |
| Jubilejas, strongpoint | 32.0 | 24.0 |
| Tower, strongpoint | 28.4 | 20.5 |
| Tower, breach 1 | 28.5 | 20.5 |
| House 16, breach 1 | 31.7 | 28.8 |
| Dārza iela, strongpoint | 15.4 | 12.1 |

At the strongpoint of house 16 the graphics card is the limit and gives its frames in pairs (0 and 33 ms). There the median says nothing. The mean is 19.9 ms before and 17.3 ms after.

![Before, after, difference x 3](img/2026-12-29-pipelines/before-after-difference.webp)

Only the wind and the movement of the hands differ. With a clock that stands still, 2 to 23 of 1.3 million pixels differ when the depth draw calls are left out. As many differ between two pictures of the same build.
