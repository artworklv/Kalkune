# The first visit is 6 seconds shorter on a Mac

Date: 2026-12-30.

## The fault

At the first visit a Mac makes all shaders of the game before the first picture. That took 31 to 35 of the 52 seconds. The game asked for 167 shader programs. We drew the strongpoints, the guns, the vehicles, the weathers and a walk by day and by night. About 55 of them were in no picture.

## What changes

- The list `data/rare.json` has the programs that no scene of the game draws. The loading does not wait for them any more (`web/src/shaders.js`).
- If something needs one of them after all, the game makes it at once. That frame is long, and the thing shows a moment later.
- Small programs of the first hit on you, the start of a siege, the map and the settings are now ready before the game starts. Before, a frame waited for them.
- The 4 programs of the far town are ready too. On a Mac the game stopped for 0.2 s when the town came, some 4 s after the start.
- `tools/rare.mjs` makes the list again after new scenes. A new shader is not in it, so the loading waits for that one.

## Checks

Computer: Mac (M1 Pro, Metal, 2790 x 2064), its screen saver on. First visit = with shaders that the Mac did not know. No server: the time ends with the first picture. These visits had a list with 41 programs. The list in this version has more, so the visit can be a little shorter.

| | Before | Now |
| --- | --- | --- |
| First visit | 51.4, 51.6, 52.2 s | 45.3, 45.7, 46.0 s |
| Return visit, the same version before it | 18.6, 19.6 s | 18.2, 19.3 s |
| Return visit, another version before it | 29.5, 29.6 s | 30.0, 30.8 s |
| Frames over 100 ms in 90 s of a walk | 2 | 3 |
| Frames over 100 ms in 90 s of a fight | 5 | 5 |

- An old page with the new `programs.bin`, and the new page with an old one, start without a fault (Linux).
- The new page with the list of this version ran on Linux only, not on the Mac.
- After the start, a fight, a night, the map and the settings the page makes no more programs (before: 4, Linux). We did not measure the far town on a Mac again.
