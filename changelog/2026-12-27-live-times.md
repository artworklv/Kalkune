# The times of the live page, and its long frames

Date: 2026-12-27. Owner requirement 80.

## The live page

GitHub Pages with the version 1c194f3, Chromium 1280 × 720 without a window, RTX 4060, no other browser, load of the machine 3.2 to 3.7. From the address to the moment when the player can play. The world was in each picture, no file failed.

| Visit | Time | Loaded |
| --- | --- | --- |
| First | 61.2, 37.7, 37.4 s | 141 to 143 MB, 140 to 143 requests, 13 or 14 at one time |
| Return | 28.8, 29.7, 28.7 s | nothing |

The network was busy for 57.6, 33.5 and 33.1 s of the first visits: in the first one GitHub sent slowly. Before the small textures and the early files a player waited 57 s after the click on Play.

## Which frames are long

`tools/visits.mjs --log` names the module of each frame over 0.5 s. It is the module that is ready next after the frame began. A first visit on the live page has 13 to 16 of them:

| Work | Frames | Length |
| --- | --- | --- |
| The house and the yard, environment (`net` in the log) | 8 to 13 | 0.5 to 1.4 s |
| Trees and grass (`plants`) | 1 | 0.8 to 1.4 s |
| Lamps, audio, territory, destruction, vehicles | 0 to 1 each | 0.5 to 0.8 s |
| The map and the begin of the first picture (`map`) | 1 | 1.2 to 2.1 s |
| The rest of the first picture | 0 to 1 | 0.7 s |

A return visit has 5 to 7 frames of the first picture with 0.5 to 1.9 s, because the building ends before the shaders.

Most of this is one call that waits until the driver has made the shaders of this moment, not work of the module.

## What changes

- **`Pace.rest()`**: the building of the site, the start between two modules and the warm-up give the page a frame each 0.12 s, not after a fixed number of things. A version with pauses inside the weapons, the vehicles and the map too had a longest frame of 1.5 to 2.0 s in a first visit, before 2.3 and 2.4 s. These pauses are out again: a module drew and heard the server before its setup had ended. The version without them is not measured.
- `tools/visits.mjs` waits for a quiet machine and gives no number under load: another program doubled the times once.
- `tools/programs.mjs` fails with less than 150 programs.

## Tried without success

- Two shaders at a time in place of four: 9 or 10 long frames in place of 15 to 17, but a first visit takes 4 to 5 s more and a return visit 2 s more. It is one number (`atOnce` in `web/src/shaders.js`).
- The programs of the sky and the menus in advance, and one part of the world more in each picture: no clear gain.

## Known limits

- The page still stops for 0.5 to 2 s about 15 times in the loading. Between them it moves.
