# Smoke and sky take less work of the graphics card

Date: 2026-12-30.

## The fault

- **Smoke.** The large gun of the BTR makes a cloud before the sight. While it fired, this cloud was the second largest part of a frame after the ground. The graphics card worked on each particle also where a wall, the hull or the black ring of the sight is before it. And only a third of each particle has smoke in it: the card mixed the empty rest into the picture too.
- **Sky.** Each pixel of the sky made two noises for the clouds, also where no cloud is.

## What changes

- A particle is not calculated behind a thing that is nearer.
- A pixel of a particle without smoke, fire or light ends at once.
- The second noise of the sky is made only in a cloud.

## Checks

Chrome, Linux, RTX 4060, 2790 x 2064 at 100 %. The cloud stands still, and the old and the new way take turns in one visit. Work of the graphics card for all that is transparent, in ms:

| Picture | Before | Now |
| --- | --- | --- |
| BTR, wide, the large gun fires | 1.24 | 0.69 |
| BTR, near, the large gun fires | 2.42 | 1.09 |
| A car explodes 14 m away | 0.81 | 0.41 |

- With the whole game stopped, the pictures of both ways are equal in each of the 5.8 million pixels. In the explosion some pixels differ by 1 step of 255.
- The sky takes 25 % less work when it is clear, and 15 % less with clouds. We compared two visits of each version, with the last pass of the picture as the measure. One of the four visits had a disturbed value for the clouds, and we did not use it.
- The sky is equal in each pixel by day, at dusk and by night, clear and with clouds. In rain the falling drops differ, as much as between two visits of the old version.
- We did not measure it on a Mac.
