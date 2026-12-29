# No black frame, a sharp picture with a slow processor, all programs in the file

Date: 2026-12-29. Pull request: [206](https://github.com/edgarMeinart/Kalkune/pull/206). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes for the player

- The picture stays sharp when the processor is the slow part. At three places of the war on a Mac it has 95 to 100 % of its size, before 60 %. The price there is 0.2 to 1.5 ms in the mean time of a frame.
- The world does not go black for a frame when something new comes and the driver is slow.

![The strongpoint of the manor on a Mac: 60 % on the left, 100 % on the right](img/2026-12-29-last-render/manor-60-and-100.webp)

## The size of the picture

Before, only the time between two frames set the size of the 3D picture. A slow processor makes that time long too, but a smaller picture does not help it. Now the picture gets smaller only when the frames come late **and** the graphics card is the cause (`game/environment/picture_size.gd`):

- The browser tells the time of the card (`EXT_disjoint_timer_query_webgl2`, as in the old game): this time decides. A frame asks once and reads an answer only when it is there (`web/src/cardTime.js`).
- The browser does not tell it: the time between the frames decides. The size stays when the page itself works for 70 % of a late frame or more. On a Mac the page waits in its frame for the graphics process of Chrome, so that wait counts too.
- With Metal the extension is there, but its number is wrong: about 90 ms for a frame, at 60 frames in a second. So a Mac counts as a browser that does not tell.

Both ways in one page in turn (A B A B), M1 Pro, Chrome at 60 Hz, 2268 x 1290 pixels at full size, noon:

| Place | Size before | Size now | Mean ms before | Mean ms now |
| --- | --- | --- | --- | --- |
| Manor, strongpoint | 60 % | 100 and 95 % | 23.7 and 23.9 | 25.2 and 25.2 |
| Jubilejas, strongpoint | 60 % | 95 % | 21.6 and 21.5 | 22.8 and 22.8 |
| House 16, breach 1 | 60 % | 95 % | 26.3 and 28.7 | 27.8 and 28.9 |

At the manor the median goes from 16.7 to 33.2 ms: about half of the frames take two pictures of the display in both ways, a little more now.

With an artificial load, in the yard at noon:

| Load | Mac, size | RTX 4060, size | RTX 4060, the browser tells for the card |
| --- | --- | --- | --- |
| None | 100 % | 100 % | 10 ms |
| 40 ms more work of the page in each frame | 100 % for 20 s | 100 % for 20 s | 46 ms |
| A heavy pass on the card | 85 %, and 60 frames in a second again | 60 % after 8 s | 28 ms, then 15 ms |
| None again | 100 % after 10 s | 100 % after 28 s | 11 ms |

With a slow page the time of the card has its pauses in it. So it counts only when it is longer than the work of the page.

The question to the card costs less than this measurement can show: the median of 6 blocks of 200 frames with and without it, in turn, differs by 0.3 ms in the yard, 0.3 ms in a flat and 0 ms in the park (frames of 5 to 7 ms). A Mac asks nothing.

## The black frame

The engine draws the depth of all things first and their colours after that. When a light changes, the colours need another program. The depth was in the picture already, so all things were black for this one frame.

`web/src/shaders.js` sees this at the first colours that are late. It does not show this frame, so the last picture stays, and the next 6 frames draw no depth first. The thing is missing until its program is ready, as before.

![Main on the left, now on the right](img/2026-12-29-last-render/black-frame.webp)

Test: each new program is ready 600 ms after its start. 18 changes: the shadow of the sun, fog, zombies, rocket, scope, car, dusk, night, a flat, the stairs, rain. Each frame of the page was looked at.

| | Frames | With a program that is late | Almost all black | Held back |
| --- | --- | --- | --- | --- |
| Mac, before | 2949 | 486 | 2 | 0 |
| Mac, now | 3143 | 422 | 0 | 7 |
| Linux, before | 2838 | 648 | 2 | 0 |
| Linux, now | 3664 | 485 | 0 | 6 |

- Only single frames are held back. The old picture stayed for 18 to 169 ms until the end of such a frame.
- The test also marks frames with a dark part of 3 to 8 %, before and now. We looked at the worst of each change: the tube of the scope while the gun comes up, as in the old game, and windows that have no light yet in the first moment of the night.

## The programs of the first picture

The line `programs:` did not count the programs that the engine waits for. On a Mac 9 programs of the first picture were not in `programs.bin`:

| Programs | Why |
| --- | --- |
| 5 of the canvas | The engine writes a limit of the card into the text: 256 lights with SwiftShader, 64 on a Mac. The page changes this line now (`fit` in `shaderStore.js`). |
| 3 that write a buffer | The file did not take them. |
| 1 of `occlusion.js` | Our own: 81 ms in the first frame. It starts with the first program now. |

The copy of a mesh in `warm_up` (`environment.gd`) also lost the materials of its surfaces. The engine drew its grey material in place of them: 5 programs that nobody needs, and one of them only in some visits.

Now `tools/programs.mjs` opens the page a second time with the limits of a Mac and fails when a program is missing. 5 runs in a row gave the same 188 programs and no missing one. A visit on Linux with NVIDIA asked for no other program in the first picture, with zombies, a shot, the scope, a rocket, the car, at night, in the rain and in a flat. The Mac was counted before the merge of [the render pipelines](2026-12-29-pipelines.md): 0 were missing in its first picture.

## Checks

- `game/tests/test_picture.gd`: a slow card, a slow processor, both, no extension, no answer, a jump of the clock, a menu.
- `web/test/cardTime.test.mjs` and `web/test/shaders.test.mjs`: nobody waits for an answer, Metal, the held frame, the programs of the file.

## Known limits

- 4 programs of the city beyond the river come with the first look at it, some frames late.
- Without the time of the card, a page that works for less than 70 % of a late frame still gets a smaller picture, also when another program is the cause.
- Windows was not measured.
