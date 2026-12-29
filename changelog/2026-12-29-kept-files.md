# A visit after a release loads only what changed

Date: 2026-12-29.

## The cause

The log of the live server had a visit with 90 s from Play to the game, on a Mac, shortly after a release.

GitHub Pages gives each file a new ETag at each release, and a browser may keep a file for 10 minutes. So the first visit after a release loaded all files again. Most of them were not new: a local build from the morning had the same bytes as the live page for 220 of 257 MB.

This is one part of the 90 s. The log did not tell how the rest splits.

## What changes

- The build writes `files.json` with the SHA-256 of 119 files. The page and its workers keep each file by its hash (`web/src/kept.js`).
- The page compares the hash before it keeps a file. When the bytes are wrong, it asks one more time.
- An old page and a new page can be open at the same time. Each one asks for its own hash.
- When the disk is full, the page takes out the files of older releases and tries again. When there is still no place, the game loads as before.
- 20 s after the first picture, the page takes out all files that this release does not have.
- The line `load` in the event log has the time of each stage, the MB, the programs and the seconds in which the tab was hidden. `docs/modules.md` explains each word.

## Measurement

Chromium 1280 x 720 without a window, RTX 4060, a local host with 200 Mbit/s, gzip and new ETags after a release (`tools/host.mjs`). Two runs. Other work ran on the computer, in the second run much of it. So the MB are good numbers, and the times are not.

| Visit | From the host until the first picture | From Play to the first picture |
| --- | --- | --- |
| Empty browser | 130.9, 132.0 MB | 29.4, 29.7 s |
| After a release that changed no model | 0.4, 0.4 MB | 26.2, 38.4 s |

The stage `shaders` was the longest one in each visit: 10.3 and 12.8 s with an empty browser, 13.1 and 20.6 s after a release. In the last visit all programs were ready before this stage began, so the driver is not the only cause. This is the next work.

## Checks

- `web/test/kept.test.mjs`: a release, a broken file, an old page beside a new one, a full disk, no cache and no list. Also half of an engine file and the length of the line.
- `game/tests/test_net.gd`: the stages in the line.

## Known limits

- The first visit after this release loads all files one more time.
- The kept files need about 260 MB on the disk. The browser can remove them.
- On a fast line and an idle disk the time saved is small, as the table shows. A slow line saves more: 130 MB need 21 s with 50 Mbit/s (calculated).
- There is no measurement on a Mac and none with 50 Mbit/s. The next visits in the live log give the times of a Mac.
- `tools/visits.mjs` hung in three runs before the page asked for its first file. The cause is not known, so the two visits above come from a smaller script.
