# What walls hide is not drawn

Date: 2026-12-28. Pull request: [#NN](https://github.com/edgarMeinart/Kalkune/pull/NN). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes for the player

A frame needs less time, most of all on the stairs and before a house. The picture is the same.

## Why

The engine draws all that is in the direction of the view, also what stands behind a wall. On the stairs of house 16 this was the whole street behind it, the people of the yard, the cars and the city on the other bank. The old game asked the graphics card what is hidden (`occlusion.js`). The port did not do this. The occlusion culling of Godot is not in its web build.

## How it works

- `game/core/occlusion.gd` makes a box for each house, each section of it, its doors, lamps, curtains and furniture, each tile of the territory, the city, each person and each vehicle.
- `web/src/occlusion.js` draws the boxes between the depth and the colours of a frame, without colour and without depth, each in a query. The query tells if a part of the box is in front of what is drawn already. The page never waits for an answer: it reads only the answers that are there, 1 or 2 frames later.
- A box without a visible sample in 2 answers in a row is hidden. A box in a hidden house is not asked.
- A hidden thing gets a visual layer that no camera sees. The lamps and the sun still see it, so its shadow stays.
- The rules of the old game keep the picture right in a turn of the camera: a box that was only partly in the view shows at once when the turn brings the rest of it. Nothing is hidden after a jump of the camera, while a door, a gate or a curtain moves near the eye, after a new hole in a wall, and in the picture of a scope.

## Measurement

Mac with an M1 Pro, Chrome 159, window 1728 x 1000 at pixel ratio 2, nothing else on the Mac. Medians of 100 frames in ms. After a warm-up page the builds ran in the order main, new, old, old, new, main, and each page was at each place 2 times.

| Place | Main (with pull request 85) | Now | Old game |
| --- | --- | --- | --- |
| Stairs at night | 33.9 33.8 34.2 33.4 | **23.6 23.4 23.5 23.3** | 27.2 27.2 27.1 27.2 |
| Yard at noon | 27.0 27.3 27.4 28.6 | **22.1 21.9 21.9 21.5** | 23.9 24.2 24.3 24.1 |
| Flat at night | 23.0 22.4 23.3 23.0 | **18.9 19.1 19.1 19.0** | 17.2 15.8 17.1 17.1 |
| Yard at night | 38.4 37.4 38.8 42.0 | 38.5 33.8 38.6 39.2 | 38.2 37.6 38.2 37.9 |

The yard at night differs too much from run to run for a clear number. With the change switched off and on 7 times in one page it was 4.2 ms faster (39.0 and 34.2).

The old game ran without its dynamic resolution, with the same number of pixels.

## The 2 ms at noon

The first measurement of the day said that the yard at noon lost 2 ms between the pull requests 75 and 79. This was mostly the fault of pull request 85: some pages had the slow form of the last pass and some the fast one. With the fast form in all builds, in the order 1 to 6 and back:

| Build | Yard at noon |
| --- | --- |
| c3af8f0, before pull request 74 | 28.1 26.2 29.1 28.7 |
| 2743af7, with 74 | 27.2 26.6 27.3 27.2 |
| 531304b, with 76 and 77 | 27.1 26.2 27.5 27.5 |
| 8326f2a, with 78 | 28.7 28.7 28.7 27.3 |
| ffa0212, with 80 and 81 | 29.1 28.7 28.7 28.7 |
| 2baad4a, with 79, 82 and 83 | 28.8 29.1 29.2 29.1 |

The difference between the first and the last build is less than 1 ms, as much as one build differs from itself. No pull request took 2 ms. The ambient occlusion of pull request 80 (radius 2.5 in place of 1.0) costs 0.6 ms in the same page. It stays, because it makes the corners as dark as in the old game.

Draw calls and triangles of a frame:

| Place | Draw calls before | Now | Triangles before | Now |
| --- | --- | --- | --- | --- |
| Stairs at night | 2293 | 931 | 5.1 million | 2.3 million |
| Yard at noon | 1756 | 891 | 4.9 million | 3.2 million |
| Yard at night | 2202 | 1216 | 4.1 million | 2.4 million |
| Flat at night | 1415 | 707 | 3.1 million | 2.0 million |

What is left in the yard at noon is mostly the shadow map of the sun and what the player sees.

## Checks

- 40 places at random in and round house 16, by day and by night, with the time stopped: the same picture with and without this change. Two places differ, by the leaves of a bush in the wind and by a player who still moved by a part of a pixel.
- 8 ways of the camera, frame by frame, with and without this change: a walk and a run round the corners of houses 16 and 18, a turn of 360 degrees in 0.4 s in the yard and in a flat, the stairs, and a street. No wall, house or room is missing in a frame. Only a camera that flies out through a wall sees a far house 1 or 2 frames late.
- `tools/flashes.mjs` has 3 new cases: a turn of 180 degrees in one frame, an entrance door that opens at once, and a jump out of a flat into the yard. In each, the first frame has all that the settled picture has (0.3 to 1.9 apart, the limit is 4).
- `web/test/occlusion.test.mjs`: the rules for a turn, a jump, a box in a box and a box that moves.
- `tools/pictures.json` has the new numbers of draw calls. The pictures are as before (0.3 to 2.0 apart, the limit is 4).

## Limits

- Trees, grass, zombies and the simple far tiles are drawn as before.
- While the camera moves more than 0.8 m in a frame, nothing is hidden: 86 km/h at 30 frames in a second.

No screenshots: the change is not visible.
