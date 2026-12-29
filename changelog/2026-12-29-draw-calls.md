# Fewer meshes in the site: up to 6 ms less in a frame on a Mac

Date: 2026-12-29. Pull request: [214](https://github.com/edgarMeinart/Kalkune/pull/214). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- The game runs faster where many houses of the site are in the view, also when they are far away: at the manor, at Jubilejas and at breach 1 of house 16. The picture stays the same.

## Cause

The site had one mesh for each section of a house and each material: 2,044 meshes. Most of them are small. At the manor, all houses of the site stand far away, and their walls needed 1,600 draw calls and 11 ms of a frame of 25 ms. The processor was the slow part, not the graphics card.

## Repair

- `web/src/site.js` joins the meshes with fewer than 1,000 triangles that have the same house and the same material, over all sections: 877 meshes now. Large meshes stay in their section. Glass, and materials with holes in the picture, also stay.
- `game/core/occlusion.gd` hides a joined mesh together with its house.
- The triangles and the materials are the same as before. A script compared them for each house and material. The meshes for the shadows are the same to the last byte. There is no second copy in the memory.

## Measurement

Mac with an M1 Pro, Chrome with Metal, 2160 x 1350 pixels. 3 pages of each build in turn, mean of a frame in ms.

No limit of 60 Hz, dynamic resolution off:

| Place | Before | After | Draw calls before | After |
| --- | --- | --- | --- | --- |
| Manor, strongpoint, noon | 25.2 | 19.2 | 2,261 | 1,617 |
| Jubilejas, strongpoint, noon | 22.4 | 19.5 | 2,163 | 1,531 |
| House 16, breach 1, noon | 27.3 | 24.7 | 2,002 | 1,538 |
| House 16, strongpoint, noon | 20.6 | 20.4 | 1,365 | 1,030 |
| House 16, strongpoint, night | 25.1 | 25.0 | 1,255 | 991 |
| Yard, night | 21.4 | 21.5 | 781 | 763 |
| Flat, noon | 14.0 | 14.2 | | |
| Flat, night | 14.6 | 14.5 | | |
| Stairs, night | 20.0 | 20.0 | 1,079 | 1,061 |

In the flat the number of draw calls changes from frame to frame, so it is not in the table. The number of triangles is the same or up to 7 % higher outside of the flat.

As a player sees it, at 60 Hz with the dynamic resolution. The size is the part of the full picture, median of 3 pages:

| Place | Before | Size | After | Size |
| --- | --- | --- | --- | --- |
| Manor, strongpoint, noon | 24.9 | 1.00 | 19.4 | 1.00 |
| Jubilejas, strongpoint, noon | 22.4 | 1.00 | 20.4 | 1.00 |
| House 16, breach 1, noon | 27.4 | 1.00 | 23.7 | 1.00 |
| House 16, strongpoint, noon | 17.7 | 0.85 | 17.9 | 0.85 |
| House 16, strongpoint, night | 17.4 | 0.70 | 17.5 | 0.70 |
| Yard, night | 17.4 | 0.85 | 17.2 | 0.85 |
| Flat, noon | 16.7 | 1.00 | 16.7 | 1.00 |
| Flat, night | 16.7 | 1.00 | 16.7 | 0.95 |
| Stairs, night | 17.8 | 0.85 | 18.3 | 0.90 |

The first three places still lose frames: 60 frames a second need 16.7 ms.

The worker needs 5.4 s in place of 5.2 s to make the site, on a computer with Linux, mean of 3 runs. This is less than the runs differ.

## Pictures

Left before, right after: the manor, a hole in a joined wall, a fallen balcony, and an open entrance at night. The stones fall by chance.

![Before and after](img/2026-12-29-draw-calls/views.webp)
