# Fewer render pipelines in a fight at house 16

Date: 2026-12-29. Pull request: [209](https://github.com/edgarMeinart/Kalkune/pull/209). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- A fight at house 16 has room below the limit of 96 render pipelines that Chrome has on a Mac. The picture stays the same.

## Cause

[An earlier change](2026-12-29-pipelines.md) brought the views below the limit, but with little room: 94 at house 16 without a fight. A fight adds things, so 16 of 399 views had more than 96. Such a view is slow, because Chrome makes all its pipelines again in each frame.

## Repair

- The ground of a tile and the interiors have one shader. The uniform `earth` tells them apart.
- The car has colours in its vertices, as the BTR-80 has, and the furniture has places for a picture, as the vehicles have. So they all have the same form.
- The engine does not compress the vertices of the bodies of the players. No other mesh of the game is compressed.
- `LIMIT` in `web/src/pipelines.js` is 90 now, before 94.

## Measurement

`tools/pipelines.mjs`: the most pipelines in a view over a turn of 360 degrees.

| Place | Before | After |
| --- | --- | --- |
| House 16, breach 1, noon | 94 | 85 |
| House 16, strongpoint, night | 86 | 79 |
| Manor, strongpoint, noon | 80 | 74 |
| Jubilejas, strongpoint, night | 92 | 88 |
| Tower, breach 1, noon | 92 | 86 |

An assault at house 16 for 130 s with a server on the same computer, one run of each build. The two fights are not the same.

| | Before | After |
| --- | --- | --- |
| Most pipelines in a view | 104 | 98 |
| Views with more than 96 | 16 of 399 | 4 of 380 |
| Pipelines made new in a frame, 90 % of the views | 8 or fewer | 3.5 or fewer |

There is no measurement of the frame time on the Mac for this change.

## Pictures

Before, after, and the difference 4 times brighter: house 16 at noon and at night, and its breach 1. Leaves, clouds and stars move between two pictures.

![Before, after and the difference](img/2026-12-29-fight-pipelines/views.webp)
