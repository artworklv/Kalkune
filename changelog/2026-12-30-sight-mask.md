# Nothing is drawn behind the black ring of a sight

Date: 2026-12-30.

## The fault

The sight of the BTR shows a round picture. All round it is black, and that is about half of a window of 4 to 3. But the graphics card first drew the ground, the sky and the smoke there too, and then covered them with black. The binoculars did the same with 40 % of the picture.

## What changes

- Before the colours of a frame, the page puts the nearest depth on all that the ring covers. So the card makes no colour there.
- The edge of this mask is 0.4 % of the height behind the edge of the ring, in the full black.
- The mask follows the ring in each frame. When the player leaves the sight, all is drawn in the same frame.
- The mask uses a small program that the page has already. So there is no new program to load.
- The soft shade in corners (ambient occlusion) is not calculated for the sky and behind the ring. Its result for the sky is zero anyway.
- The sights of rifles stay as they are. Only the corners of their small picture are not seen, and a mask there saved less than 1 %.

## Checks

Chrome, Linux, RTX 4060, 2790 x 2064 at 100 %, 40 zombies, by day. Ten pairs for each view, with and without the mask in turn, in one visit. Work of the graphics card in ms, median:

| View | Without | With | Saved |
| --- | --- | --- | --- |
| BTR, wide | 4.61 | 4.03 | 13 % |
| BTR, near | 4.93 | 4.38 | 13 % |
| BTR in the yard of house 16 | 5.41 | 4.47 | 17 % |
| Binoculars | 3.95 | 3.69 | 7 % |

- Each of the 40 pairs saved work.
- We compared the pictures by the distance from the middle. At the edge of the ring and in the black, two pictures with and without the mask differ as little as two pictures without it.
- The smoke of the large gun of the BTR costs as much as before: smoke did not look at the depth. That comes with [the next change](2026-12-30-smoke-and-sky.md).
- The app without a browser does not have the mask.
- We did not measure it on a Mac.
