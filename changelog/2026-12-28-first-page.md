# The first page of the game on a Mac is as fast as the next one

Date: 2026-12-28. Pull request: [#NN](https://github.com/edgarMeinart/Kalkune/pull/NN). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes for the player

On a Mac, the first page of the game after the start of the browser needed 5 ms more for each frame, and this did not end. A page that came after another page of the game was fast. Now the first page is as fast.

## Cause

- The last pass (`game/environment/final.gdshader`) draws the whole screen. It asked `isnan()` and `isinf()`.
- Chrome on a Mac draws with Metal. Its translator (ANGLE) turns off the fast mathematics of a program that calls one of these functions. The compiler then uses slow and exact forms of `pow` and `log2` in the whole program, and this pass has many of them.
- When the browser takes a program from the cache of an earlier page, ANGLE does not know that the program had such a call. The field `hasIsnanOrIsinf` is not in the data that `saveShaderInternalInfo` writes (`ProgramExecutableMtl.mm`, also in the branch 8154 of Chrome 159). So the next page got the fast form of the same program.
- The old game has no program with these functions. Its pages can push our program out of the cache, and then the next page of this game was slow again.

## What changes

- The last pass looks at the bits of the number: a number with all bits of the exponent is not a finite number. The result is the same, and the program keeps its fast mathematics.
- `web/test/fastMath.test.mjs` fails when a shader of `game/` or `web/src/` calls one of the two functions.
- `tools/programs.mjs` looks at all texts that the page gives to the driver, also those of the engine, and the build stops when one calls them. The shaders of the engine do not call them.

## Measurement

Mac with an M1 Pro, Chrome 159, window 1728 x 1000 at pixel ratio 2, nothing else on the Mac. Each value is the median of 100 frames in ms, in a fresh browser with an empty profile. The builds ran in a mixed order. All builds are main at 2baad4a, with pull request 82.

| Page | Flat at night | Yard at noon |
| --- | --- | --- |
| Before, first page | 28.2, 28.3, 28.6, 28.6 | 33.3, 33.3, 33.3, 33.3 |
| Before, only the two calls cut out of the text, first page | 22.9, 22.9 | 27.4, 27.5 |
| Now, first page | 23.0, 23.3, 22.4 | 27.8, 27.5, 27.8 |
| Before, second page | 23.2, 22.7 | 28.3, 28.5 |
| Now, second page | 23.2 | 28.0 |

| Page | Stairs at night | Yard at night |
| --- | --- | --- |
| Before, first page | 40.6, 41.2 | 44.1, 43.4 |
| Now, first page | 35.8, 36.0 | 43.5, 42.9 |

Each number is the second of two medians on one page; the first one is within 1 ms of it.

The flags `--disable-gpu-program-cache` and `--disable-gpu-shader-disk-cache` do not change this: the second page is fast with them too. So the program comes from a cache in the memory of the graphics process.

## Limits

- The measurement is from one Mac. A computer with another driver has no change that we know.
- The first page of the old game is still faster: 17 ms in the flat and 24 ms in the yard.

No screenshots: the change is not visible. 12 places in two builds on Linux were compared, and only moving things differ (leaves, grass, the own gun).
