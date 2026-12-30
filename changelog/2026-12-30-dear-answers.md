# Fewer waits for the graphics card in Firefox

Date: 2026-12-30.

## The fault

The game asks the graphics card which houses and things a wall hides. In Chrome an answer costs nothing. In Firefox each answer waits for another process. At house 16 the game asked 133 times in a frame, and that took 6 ms.

## What changes

- The page measures how long the answers take. If they take more than 3 ms in a frame for 60 frames, they are dear. The name of the browser is not used.
- Then the page waits until all answers of a frame are there, and asks for each one only once. It also asks half as often.
- An answer comes some frames later then. So the boxes round the things get larger when the camera moves. So a thing shows in time.
- A door that opens, a hole and a jump show all things at once, as before.
- Chrome keeps the old way.

## Checks

Firefox 162, Linux, RTX 4060, 3184 x 1325 at 90 %. Time of a frame in ms, before and after:

| Place | Pair 1 | Pair 2 | Pair 3 |
| --- | --- | --- | --- |
| House 16 | 18.7, 15.5 | 18.4, 15.8 | 18.1, 16.2 |
| Lake road | 11.6, 11.7 | 11.7, 12.0 | 12.4, 13.4 |

- At the lake road the work of the page is half as long, but the graphics card sets the speed there. So the number of frames stays the same.
- Three earlier pairs, with other work on the computer, showed no clear gain at house 16: 21.2 ms before and 21.3 ms after.
- We compared each frame of a fast turn, a slow turn and two runs with the picture of a camera that stands still. Before, 69 boxes came late. After, 25 came late. In one more run we hid each late box and compared the pictures: no part of the picture was missing.
- We did not measure Firefox on a Mac or on Windows.
