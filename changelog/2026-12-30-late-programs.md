# No shot, blast or fire makes a program of the graphics card in the game

Date: 2026-12-30.

## The fault

A new program of the graphics card stops the picture for about 0.1 s. Two of them were still made in the game:

- At the first shot at night near a street lamp of the town a frame was 84 ms long. For the engine a thing near a lamp needs another program. This is so also when it takes no light, as the flash of a gun. The loading did not know this program.
- The first look at a wall of house 16 at night: 90 and 116 ms. A lamp gives the ground a shadow there. The list of the rare programs said that no scene draws it.

## What changes

- Things without light have one program, with and without a lamp near them (`unlit` in `web/src/passes.js`). The part of the text that runs is the same for all 36 of these programs. So the loading has 8 programs less.
- The shadow of the ground near a lamp is in the loading again (`data/rare.json`).
- `tools/blasts.mjs` is new. It sets off seven kinds of blasts and five kinds of fires, by day and by night. It fails when one of them makes a program, or when a frame is longer than 50 ms.

## Checks

Linux, NVIDIA, Chrome.

- `tools/blasts.mjs`: 42 steps, no program, no frame over 50 ms.
- A fight with 60 zombies at night at Tirgonu iela, three times, made no program. The longest frame was 31 to 41 ms. Before, it made one program, and the frame was 84 ms.
- `programs.bin` has 146 programs, 7 of them rare. Before, 154 and 8.
