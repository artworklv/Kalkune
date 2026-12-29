# The loading does not stop the tab

Date: 2026-12-28. Pull request: [#152](https://github.com/edgarMeinart/Kalkune/pull/152). Part of issue [44](https://github.com/edgarMeinart/Kalkune/issues/44). Owner requirement 80.

## What changes for the player

- The tab answers while the page loads. Before, it stood 13 to 19 times for more than 0.5 s, on a Mac up to 7 s. Now this happens not at all or once.
- A first visit is ready about 3 s earlier on our Linux computer, and about 14 s earlier on a Mac that has no program of the game yet.
- A key in the menu is taken at once while the files come. After Play, 55 of 59 keys are taken in 0.2 s, before 33 of 65.

## Which call waited

A trace of Chrome shows the work of the graphics process. Its one thread does the calls of WebGL, the pictures of the browser and the end of each program.

| Wait | Cause |
| --- | --- |
| `checkFramebufferStatus` (7 to 8 s in all), `getProgramParameter`, `getBufferSubData`, `readPixels` | The call needs an answer, so it waits until the graphics process has done all calls before it. |
| `bufferData`, `texImage2D`, `texSubImage3D`, `vertexAttribPointer` | The queue of the graphics process is full. |
| Linux: the graphics process itself, 14 of 24 s | With NVIDIA the last step of a program (0.1 s, up to 0.3 s) is work of this thread, not of the threads of the driver. The browser looked at `KHR_parallel_shader_compile` for all programs and ended up to 5 of them in one go. |
| Mac: the first draw call of a program | Metal makes the program for the state of the call and needs 0.2 s, and up to 1 s while it makes others. |
| No call: the page itself | The engine wrote the texts of 418 programs in one picture (1.2 s). A module read its scripts and unpacked 2 large textures in one step. |
| No call: 0.6 to 0.9 s in some visits | The engine asks twice if there is WebGL. The browser took these 2 forgotten contexts away while the driver worked. |

## What changes

- **One end at a time** (`web/src/shaders.js`): on Linux the page asks for the end of one heavy program or 3 light ones, with `validateProgram()` and a fence. No answer is needed, so the page does not wait. On Metal and Direct3D the extension stays, because there the end is short.
- **First draw calls have a budget**: a frame measures them and leaves the rest for the next frame, after 100 ms in the loading and 20 ms in the game. On a Mac they come after all programs are made.
- **Fewer questions** (`web/src/glState.js`): the page knows the answer for a new framebuffer and for a buffer that nobody has written.
- **Cheaper shaders**, a quarter less work for the driver: a loop with a constant end stays a loop, the noise of the ground computes 4 corners in one step, and the bones of a zombie are a loop.
- **The programs of the canvas and the last passes** are in `programs.bin` too, so they are ready before the first draw call.
- **Short steps of the page**: the scripts of the modules are read while the site downloads, the first picture shows 2 new shaders in a frame (`Shaders.reveal`), and large textures are unpacked one in a step.
- The loading page draws 60 pictures in a second at most. A page without this limit takes time from the driver.
- `tools/visits.mjs --calls` names the call that waited in each frame over 0.5 s.

## Measurement

First visits with an empty profile, both builds from a server on the same computer, in the order before, now, now, before, before, now, now, before. Chromium 1280 x 720 without a window. "Before" is main at 3ba1ed8. The frames are those over 0.5 s after the first page shows.

| Computer | Build | Ready after (s) | Frames over 0.5 s | The longest (s) |
| --- | --- | --- | --- | --- |
| Linux, RTX 4060 | Before | 34.9, 36.1, 34.5 | 17, 16, 17 | 1.8, 2.2, 2.2 |
| | Now | 31.1, 32.9, 30.3, 31.5 | 1, 0, 0, 0 | 0.53 |
| Mac, M1 Pro | Before | 60.2, 57.7, 58.7, 64.1 | 13, 19, 14, 17 | 7.0, 6.3, 6.7, 6.6 |
| | Now, a build before the last changes | 43.7, 45.9, 46.1, 46.3 | 1, 1, 0, 0 | 0.66, 0.64 |
| | Now, the last build | 49.9, 45.9, 43.8, 42.2 | 1, 1, 0, 0 | 0.50, 1.01 |

- The old game had 4 such frames on the Linux computer and was ready after 46 s ([boxes-life](2026-12-28-boxes-life.md)).
- An earlier text of this page gave 21.5 to 30.7 s as return visits on the Mac. That was wrong: the test browser had lost its files and loaded them again. The section below has the real return visits.
- The fourth visit of "before" on Linux is missing: an update of the graphics driver ended the runs. Return visits, and the old game beside this build, were not measured there for the same reason.
- Keys on Linux, one visit each, one key each 0.4 s, from the key to the page: before Play the median is 10 ms and the longest 12 ms (before 117 and 713 ms). After Play the median is 46 ms and the longest 429 ms (before 197 and 2109 ms).
- `tools/visits.mjs` looked at the picture in each visit of the last build on the Mac: the world was there.

## The live page

GitHub Pages with the version 4e360f0 on the Mac (Chrome with Metal, 1280 x 720 without a window), `?debug` with a server that does not exist, so nobody joined. `tools/visits.mjs --live … --salt --calls`. The world was in each picture, and no file failed.

| Visit | Ready after (s) | Frames over 0.5 s | The longest (s) | Loaded |
| --- | --- | --- | --- | --- |
| First, no files and no programs | 45.7, 44.9, 44.3, 43.7 | 0, 1, 1, 0 | 0.74, 0.53 | 147 MB |
| First, no files | 25.1 | 1 | 0.51 | 147 MB |
| Return | 18.5, 18.7, 19.1, 20.5 | 0, 0, 0, 0 | none | nothing |

- The visit with 25.1 s was started like the four others. The driver probably had the programs of an earlier visit: the changed number in the texts has only 1000 values.
- The live page before this change needed 42.0 and 33.5 s for a first visit on this Mac, with 10 to 12 such frames up to 4.7 s, and 22.3 and 20.3 s for a return visit ([mac](2026-12-28-mac.md)). Those visits did not change the texts, so the driver could have programs already. Do not compare their times with the first row.
- **Linux was not measured on the live page.** An update of the graphics driver took WebGL away there until the computer restarts.

## Checks

- 7 places in both builds on Linux and 5 zombies in the yard: only leaves, grass and the own gun differ.
- Frame time in the same 7 places, one run each: 3.7 to 5.8 ms, before 4.4 to 6.3 ms.
- Firefox 161 opens the page, the picture is right and the console has no error.
- `web/test/shaders.test.mjs` and `web/test/glState.test.mjs`: the order of the ends on OpenGL and Metal, the budget, a canvas program from the file, the answers without a question.

## Known limits

- The start of the engine, before the first page shows, is one frame of 1 s.
- The aim of 0.2 s for a key is reached before Play, and after Play for 9 of 10 keys. Some modules still work for 0.3 to 0.5 s in one step, and a key waits for it.
- Windows was not measured. It takes the way of the Mac for its programs (Direct3D).
- A Mac keeps the programs of an earlier visit, also for a new profile. Then the game is ready after about 25 s, before and now. The measurement changes a number in the texts of the shaders, so that each visit is a first one.

No screenshots: the pictures are the same.
