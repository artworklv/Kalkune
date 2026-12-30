# The automatic size of the picture finds the right size

Date: 2026-12-30.

## The faults

- **Too small on a Mac.** The picture stood at 60 % with 90 to 98 frames in a second, so a third of each frame was free. It grew only when at most 2 % of the frames of the last seconds were long. A few long frames (a tile, the memory) held it small.
- **Too large in Firefox.** Firefox does not tell how long the graphics card works. So the game tried a smaller picture and counted the long frames. At 26 frames in a second each frame is long, in the smaller picture too. So the trial never helped, and the size came back.

## What changes

- The game looks at the mean time of a frame in 3 seconds. A few long frames do not count, many of them do.
- The aim is 60 frames in a second with some time left. What is free goes to the picture, up to 100 %.
- A trial makes the picture 30 % smaller for 4 seconds. Two sizes tell how much the pixels cost, and the game takes the size between them that fits.
- A size that did not hold waits longer each time before it comes again.
- If the browser tells the time of the graphics card (Chrome on Windows and Linux), no trial is necessary, as before.

## Checks

Simulated players, size and frames in a second at the end of 3 minutes. The browser tells nothing of the card.

| Player | Old rule | New rule |
| --- | --- | --- |
| A Mac at 60 % with 10 ms for a frame, 3 % long frames | 95 %, 50 | 80 %, 63 |
| The same with a display of 60 Hz | 85 %, 54, after 120 s | 85 %, 54, after 40 s |
| Firefox with a full queue: frames of 5 and of 70 ms | 85 %, 46 | 70 %, 59 |
| The yard, display of 60 Hz | 100 %, 29 | 70 %, 57 |
| From the yard to the open country | 100 %, 57 | 100 %, 57 |
| A fight that costs the processor | 100 % | 100 % |

- One real visit with Firefox for each rule (Linux, RTX 4060, 3184 x 1325). At the lake road a frame took 18.8 ms at 100 %. The new rule went down, then up to 90 % with 57 to 64 frames in a second.
- At house 16 the new rule stayed at 100 % with 37 to 51 frames in a second. The old rule went to 85 % and had no more frames: 42 to 49. There the page waits for answers of the graphics process, so the size is not the cause.
- We did not measure it on a real Mac.
