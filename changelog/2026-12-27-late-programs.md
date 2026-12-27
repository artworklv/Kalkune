# No black shape before the shader of a thing is ready

Date: 2026-12-27. Pull request: [NN](https://github.com/edgarMeinart/Kalkune/pull/NN)

## What changes

A thing whose shader is not ready yet is missing for some frames, as this was meant. Before, it could stand there as a flat black shape, at each distance and also before other things. The black world at dusk had this cause too; [its trigger](2026-12-27-artefacts-motion.md) is gone already. This change removes the black for all other cases: a player switches the shadows off, a thing with a new shader comes for the first time, a slow driver.

## Cause

The engine draws the depth of all things first, and then the colours only where the depth is the same. `web/src/shaders.js` leaves out a draw call until its program is ready. The program for the depth is short and ready early, the one for the colours is late: the thing had a depth and no colour, and it also hid the sky and all things behind it.

## How it works now

- `shaders.js` knows which programs belong to one shader: their texts are the same without the lines that name the pass (`passOf` and `bodyOf` in `web/src/passes.js`).
- A thing gets its depth in the first pass only when its colours were drawn before and were not left out in the last frame.
- Else its depth comes with its colours: the first draw call of the colours writes the depth too, so later things are hidden as they should.
- When all programs are ready, nothing is different: in a settled place not one draw call of the depth is left out (counted in 4 places).

## How it was checked

The driver in the test "needs" 600 ms for each new program, and the shadows are switched off, so that each material needs another one. Each frame of the next 4 s was recorded.

| | Main | After |
| --- | --- | --- |
| Frames with black shapes | 71 of 84, up to 59 % of the picture | 1 of 80 |

The one frame that stays is the first: its depth was drawn before anybody knew that the colours are late.

The time of a frame is the same. `tools/speed.mjs`, 2 runs of each in turn, median ms, main → after: yard noon 6.4 and 6.8 → 6.6 and 6.4; yard at night 8.7 and 9.0 → 8.9 and 8.6; flat at night 7.2 and 7.4 → 7.9 and 7.3; stair at night 9.1 and 9.2 → 9.3 and 9.2; park 5.8 and 6.2 → 5.6 and 5.6; pond 7.0 and 7.6 → 7.1 and 7.0; street in Grīva 5.4 and 6.2 → 5.8 and 5.4. An earlier pair of runs gave 0.2 to 1.2 ms more for the new build in the park, at the pond and in Grīva; that did not come again.

After the change these ways were recorded again, each frame, and the marked frames and samples were looked at: Moskvich to Grīva by day (22 508 frames), in the rain to Randene (18 301), at night from Grīva (19 005), BTR at dusk (23 573), a walk in the yard (11 908), the first minute, fast turns, scope, car, house and far jumps (7 800).

A test in `web/test/shaders.test.mjs` draws frames as the engine does, with a colour program that is late.

## Pictures

![](img/2026-12-27-late-programs/shadows-off.webp)

## Known limits

- After the shadows are switched off or on for the first time, the world is missing until its programs are ready. This takes about a second and comes only with this option.
- The camera behind a car goes through the crowns of trees that stand at the road; needles near the camera are large and dark. The old game does the same.
