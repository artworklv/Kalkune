# The first picture waits for 8.5 MB less: the trees and the guns come in two parts

Date: 2026-12-30.

## What changes

`tools/later.mjs` divides two models of the web build:

- The pictures of the trees come with half of their size. The largest level of each picture is in `trees_top.bin`. It comes after the first picture and before the join, and the page puts the parts together (`web/src/sharp.js`).
- `weapons.glb` has the guns that each player has. The others are in `weapons_more.glb`: only the server can give them, and the page joins it after it has them.

No byte is loaded two times.

## Checks

Linux, a private server, a page without kept files. The host gives 20 Mbit/s:

| | Before, two visits | Now, one visit |
| --- | --- | --- |
| First picture | 42.6 and 42.8 s | 38.8 s |
| In the game with others | 54.3 and 54.8 s | 53.9 s |

Without a limit of the line both versions need the same time. Stills of the trees, near and far, look the same.

`web/test/later.test.mjs`: the pictures are the same as before, byte by byte. Each gun is there one time, with the same vertices and pictures.
