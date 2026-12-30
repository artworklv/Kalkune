# The houses and the ground of the town are back on some Linux computers

Date: 2026-12-30.

## The fault

On a computer with an NVIDIA card and OpenGL ES (Chrome with `--use-angle=gl-egl`), the page did not draw the houses, the ground, the fence posts and the roofs outside the yard. The browser told no error. With Vulkan the same build was right.

One shader drew the interiors, the walls outside and the ground. A number (`solid`) told it which of them it draws. The ground also reads the map of the craters. With both in one program, the driver drew nothing.

## What changes

- The ground has a shader of its own, with `solid` as a constant (`GROUND` in `game/territory/town.gdshaderinc`).
- The interiors and the walls do not have the code of the craters. They never used it.
- A shader of its own costs render pipelines. So the ground, the bushes, the far trees and the wire fences now write their depth with their colours (`OWN_DEPTH`). The draw call for their depth is gone.

## Checks

- Pictures at 4 places by day and by night. On a Mac (Metal, M1 Pro), before and now look the same. A crater in the ground of a tile looks the same too.
- With OpenGL ES and Vulkan on Linux: pictures of a version before the last change (`OWN_DEPTH`). There the houses and the ground are back. The last version was not looked at on Linux.
- `tools/pipelines.mjs` on the Mac: 12 views, each with the same number as before or one less, at most 91. Before this change it was also 91, with the katana at night. The limit of the tool is 90.
- `test_territory.gd` and `test_destruction.gd`.

## The time of a frame

- With OpenGL ES the graphics card needed 20 to 23 ms before, for a wrong picture. Now it needs 11 ms at the same places (1280 x 720, RTX 4060, at most 60 frames in a second).
- With Vulkan and on the Mac (12 to 19 ms at 2790 x 2064) the time did not change more than the measurement itself varies. So this is a repair, and it makes nothing faster where the picture was right.

![Before and now](img/2026-12-30-tile-ground/linux.webp)
