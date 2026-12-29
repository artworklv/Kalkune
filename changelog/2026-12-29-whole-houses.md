# What walls hide: the parts of a house belong to one house

Date: 2026-12-29. Pull request: [216](https://github.com/edgarMeinart/Kalkune/pull/216). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48). Found in the review of [214](https://github.com/edgarMeinart/Kalkune/pull/214).

## What changes

- Nothing for the player. The list of the things that walls hide has one box for each house again.

## Cause

`_read_site` in `game/core/occlusion.gd` read the number of the house with `int(key)` from a key as `3|K20`. In Godot this reads all digits of the text: 320. So a house whose sections have digits fell apart into one "house" for each section, and the joined meshes of a house were not with its walls. The picture was right, because each box still held its own things.

## Repair

`Occlusion.house_of(key)` reads only the part before `|`. The keys of the lamps use it too.

## Test

`test_the_meshes_know_their_house` in the suite `site`: the keys of the real site give the houses -1 to 7. It fails without the repair.

## Effect

There is no claim about speed. The site has 48 boxes fewer. Draw calls for depth and colours, Linux, 2 pages of each build, before → after:

- manor 2897, 2870 → 2817, 2880
- Jubilejas 2589, 2545 → 2546, 2587
- house 16 breach 1 2243, 2279 → 2231, 2268
- house 16 strongpoint 1452, 1487 → 1472, 1466

This is less than two pages of one build differ. At the manor 300 to 305 of 540 boxes were hidden, now 286 of 492.

## Checks

Suites site, lamps, destruction, zombies, vehicles, territory, plants and people pass. `tools/flashes.mjs`: all 11 cases pass. Pictures at the four places are the same.
