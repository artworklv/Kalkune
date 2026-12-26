# The territory: the whole map outside the site

Date: 2026-12-26. Pull request: [#10](https://github.com/edgarMeinart/Kalkune/pull/10).

## What changes

- You can walk out of the yard of the site into the whole map: 370 tiles of 256 m with the ground of the laser scan, the streets, the railways, the rivers, the lake, the sands, the mill, the placeholder houses and 2509 detailed ones. The tiles load round you while you walk or drive.
- You can go into 580 of the detailed houses (691 interiors, they load when you come near); the others have a detailed facade only. Doors, switches, lamps with a schedule, panes and lamps that break, wall holes. A window of such a house is a way out (module `glass`).
- The things of the streets: fences, gates and wickets, posts, lamp posts, signs, bins, benches. They fall after a car, a blast or shots, gates and wickets open (key E), the wires of a felled post go, and all players see the same.
- The waters with their beds and the fall in the ruin of the mill; the invisible wall on the shores of the waters that are not modelled.
- The city on the other bank of the Daugava with its bridges, churches and lights at night, and its mirror in the river.
- The measured roads of the site (`site_roads.glb`) lie in place of the old ones, with their collision, craters included.
- The far layer shows the houses, woods and the fence to 1200 m; its part of a tile hides when the tile is there.

## How it works

- A worker of the page (`web/src/tileWorker.js`, `web/src/territory/`) downloads the files of a tile from the game host (GET only), decodes them with meshoptimizer, and does the work of `townWorker.js` of the old game: the cuts, the border, the bank of the city, the things, the height field. The answer has buffers in the layout of Godot 4.7, so the page copies them to the GPU without a loop in GDScript.
- All opaque materials of a tile are one draw call for each shader: a vertex has the number of its material, the textures are layers of texture arrays, and a small table has the numbers of each material.
- The game takes each buffer out of the memory of the page only when it needs it, and spends at most 2 ms of a frame on tiles (6 ms while the ground at the player is missing). The collision comes in squares of 32 m, the nearest first; a body has at most 1500 triangles.
- `game/territory/`: `territory.gd` (plan, streaming, questions of the other modules), `tile.gd`, `squares.gd` (the queue of the collision), `houses.gd`, `things.gd`, `city.gd`, `falls.gd`, `materials.gd`, `files.gd`, `tour.gd`.
- `web/tiles.json` is the index of the files; [docs/tiles.md](../docs/tiles.md) tells how to update it.

## Changed files outside the module

- `web/src/site.js`, `unpackWorker.js`, `loader.js`: the measured roads in the site, the worker of the tiles. `site.js` skips triangles that are less than 1 mm high: Jolt refuses them.
- `game/world/site.gd`: the images that the territory shares, the heights of the ground of the site.
- `game/main.gd`: the hint and the key E for the doors, gates and switches of the territory.
- `game/player/player.gd`: the player waits for the rooms round him too (one more argument of `ready_at`).
- `game/tests/run.gd`: `-- territory` runs only the tests of one module.
- `web/test/fixtures/holes.json`: made again with `tools/old_holes.mjs`, because the ground of the site has the measured roads now.

## Checks

- `tools/check.sh`: 27 tests of the worker, 352 checks in Godot, all pass. `test_territory.gd` plays it: the player walks out of the yard, opens a door and goes in, turns a switch, breaks a pane and a lamp, a hole opens a wall and the server mends it, a car fells a fence, a gate opens, the Laucesa is wet at the mill.
- `tools/tour.mjs` in the web build (Chromium, 1280 × 720, RTX 4060, tiles from a copy on this machine): 370 of 370 tiles loaded; each interior loaded (691 of 691, in 580 houses); a player fell on up to 5 points of each tile: 1,764 falls ended on the ground, 64 in a water, 0 went through. 0 lines in the console.
- All files of the index were built once by the worker in Bun: 370 tiles, 319 detail files, 173 water files, 691 interiors, no fault.
- Real keys in the web build: the player goes to house 4891, key E opens the door, he walks in.
- Two clients and a late one on a local server: a door that one client opens and a switch that the other one turns are the same for all three; a fence that nobody hit stands up again, because the server refuses its fall (`tstand`).
- A flight over 1600 m at 40 m/s through tiles that load (first run after the start of the page): median frame 2.6 ms, 99 % below 5.1 ms, the longest frame 214 ms: the browser compiles the last shaders there (4 frames of the flight are longer than 30 ms). Without the compilation in advance it was 1540 ms. The longest work of the module in one frame: 13.3 ms. The ground was there at each frame of the flight.
- The frame in the yard, 900 frames, 2 runs of each build one after the other; other programs used the computer:

| The yard | Before | After |
| --- | --- | --- |
| Median, run 1 and 2 | 7.1 ms, 5.7 ms | 6.9 ms, 6.9 ms |
| 99 %, run 1 and 2 | 9.6 ms, 11.8 ms | 9.9 ms, 13.3 ms |
| Ready, run 1 (without shader cache for this build) and 2 | 13.4 s, 8.4 s | 27.9 s, 10.8 s |

## Screenshots

The yard before and after (the measured road with its curb):

![](img/2026-12-26-territory/before.webp)
![](img/2026-12-26-territory/after.webp)

The next pictures are from a build with the branches `port/territory` and `port/environment` together: the light, the trees, the grass and the look of the waters are of the module `environment`, which is not in `main` yet. Without it the territory has the placeholder light and still, dark waters.

Kalkūnes iela, Randene, the river bank in Grīva:

![](img/2026-12-26-territory/kalkunes-iela.webp)
![](img/2026-12-26-territory/randene.webp)
![](img/2026-12-26-territory/griva-river.webp)

The lake, the sands, the mill:

![](img/2026-12-26-territory/lake.webp)
![](img/2026-12-26-territory/sands.webp)
![](img/2026-12-26-territory/mill.webp)

The city at night, a street lamp in Grīva:

![](img/2026-12-26-territory/city-night.webp)
![](img/2026-12-26-territory/lamp-night.webp)

Key E at house 4891, a crater in a street of Randene, a fence after a blast:

![](img/2026-12-26-territory/door.webp)
![](img/2026-12-26-territory/crater.webp)
![](img/2026-12-26-territory/fence.webp)

## Known limits

- The trees, the grass, the reeds and the moving water of the territory come with the modules `environment` and `plants` (branch `port/environment`): the tiles give them their data.
- Only the nearest lit room lamp has a shadow and lights the players; the other lamps light their own room in the shader.

- The mirror of the city in the river uses the picture of the city that is on the screen: when the city is not in view, its lights are not in the water.
- Small parts of a tile (less than 1.3 m) are not drawn beyond 230 m.
- The address signs of the houses and the names of the places come with module `map`. The tyre marks and the cars that knock things down come with module `vehicles`; `things.drive` is ready for it and has a test.

<details><summary>All 370 tiles</summary>

Interiors: loaded / all. Falls: on the ground + in a water, of the points (the points on the site are not counted).

| Tile | Triangles | Bodies | Trees | Open houses | Things | Water with a bed | Interiors | Falls |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0,4 | 0 | 111 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 0,5 | 368 | 92 | 0 | 0 | 0 | yes | 0/0 | 3 + 2 of 5 |
| 1,7 | 35,858 | 64 | 168 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 1,6 | 82,508 | 113 | 522 | 0 | 0 | yes | 0/0 | 4 + 1 of 5 |
| 1,5 | 48,813 | 90 | 411 | 0 | 0 | yes | 0/0 | 2 + 3 of 5 |
| 1,4 | 6,870 | 89 | 0 | 0 | 0 | yes | 0/0 | 1 + 4 of 5 |
| 1,3 | 62 | 129 | 0 | 0 | 0 | yes | 0/0 | 4 + 1 of 5 |
| 2,2 | 30 | 154 | 0 | 0 | 0 | yes | 0/0 | 4 + 1 of 5 |
| 2,3 | 60,742 | 92 | 0 | 0 | 0 | yes | 0/0 | 1 + 4 of 5 |
| 2,4 | 269,150 | 219 | 109 | 2 | 72 | yes | 0/0 | 4 + 1 of 5 |
| 2,5 | 216,625 | 141 | 402 | 0 | 19 | yes | 0/0 | 5 + 0 of 5 |
| 2,6 | 86,467 | 81 | 1206 | 0 | 7 | yes | 0/0 | 5 + 0 of 5 |
| 2,7 | 33,222 | 64 | 878 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 2,8 | 72,677 | 82 | 39 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 3,9 | 32,768 | 64 | 122 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 3,8 | 91,423 | 96 | 875 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 3,7 | 93,484 | 74 | 959 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 3,6 | 86,424 | 72 | 150 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 3,5 | 94,861 | 94 | 111 | 0 | 15 | yes | 0/0 | 5 + 0 of 5 |
| 3,4 | 183,529 | 161 | 224 | 0 | 51 | yes | 0/0 | 5 + 0 of 5 |
| 3,3 | 244,283 | 220 | 220 | 0 | 3 | yes | 0/0 | 4 + 1 of 5 |
| 3,2 | 25,586 | 87 | 8 | 0 | 0 | yes | 0/0 | 0 + 5 of 5 |
| 3,1 | 0 | 214 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 4,1 | 0 | 152 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 4,2 | 132,080 | 151 | 164 | 0 | 12 | yes | 0/0 | 2 + 3 of 5 |
| 4,3 | 305,246 | 247 | 445 | 2 | 58 | yes | 0/0 | 5 + 0 of 5 |
| 4,4 | 227,389 | 169 | 185 | 0 | 14 | yes | 0/0 | 5 + 0 of 5 |
| 4,5 | 169,210 | 116 | 126 | 0 | 2 | yes | 0/0 | 5 + 0 of 5 |
| 4,6 | 37,407 | 64 | 0 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 4,7 | 65,244 | 69 | 59 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 4,8 | 224,932 | 163 | 963 | 1 | 8 |  | 0/0 | 5 + 0 of 5 |
| 4,9 | 32,768 | 64 | 1086 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 4,10 | 40,807 | 66 | 258 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 5,12 | 45,361 | 73 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 5,11 | 35,692 | 66 | 455 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 5,10 | 52,544 | 67 | 1171 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 5,9 | 125,960 | 79 | 563 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 5,8 | 117,866 | 106 | 208 | 0 | 10 |  | 0/0 | 5 + 0 of 5 |
| 5,7 | 88,207 | 103 | 130 | 0 | 4 | yes | 0/0 | 5 + 0 of 5 |
| 5,6 | 148,952 | 108 | 384 | 0 | 13 | yes | 0/0 | 5 + 0 of 5 |
| 5,5 | 215,393 | 144 | 369 | 0 | 4 | yes | 0/0 | 5 + 0 of 5 |
| 5,4 | 162,437 | 134 | 189 | 0 | 9 | yes | 0/0 | 5 + 0 of 5 |
| 5,3 | 109,312 | 108 | 187 | 0 | 8 |  | 0/0 | 5 + 0 of 5 |
| 5,2 | 156,552 | 138 | 130 | 0 | 12 | yes | 0/0 | 3 + 2 of 5 |
| 5,1 | 492 | 160 | 0 | 0 | 0 | yes | 0/0 | 3 + 2 of 5 |
| 6,0 | 0 | 110 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 6,1 | 0 | 139 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 6,2 | 117,442 | 121 | 190 | 0 | 10 | yes | 0/0 | 3 + 2 of 5 |
| 6,3 | 352,652 | 276 | 648 | 0 | 1391 |  | 0/0 | 5 + 0 of 5 |
| 6,4 | 154,486 | 136 | 232 | 0 | 7 |  | 0/0 | 5 + 0 of 5 |
| 6,5 | 127,293 | 107 | 620 | 0 | 8 | yes | 0/0 | 5 + 0 of 5 |
| 6,6 | 172,071 | 135 | 646 | 0 | 2 | yes | 0/0 | 5 + 0 of 5 |
| 6,7 | 243,453 | 159 | 546 | 0 | 11 |  | 0/0 | 5 + 0 of 5 |
| 6,8 | 104,283 | 101 | 170 | 0 | 2 |  | 0/0 | 5 + 0 of 5 |
| 6,9 | 61,611 | 89 | 82 | 0 | 5 | yes | 0/0 | 5 + 0 of 5 |
| 6,10 | 157,818 | 92 | 490 | 0 | 16 | yes | 0/0 | 5 + 0 of 5 |
| 6,11 | 80,496 | 84 | 1070 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 6,12 | 39,174 | 67 | 540 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 6,13 | 73,701 | 78 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 7,14 | 99,262 | 100 | 1 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 7,13 | 57,458 | 75 | 546 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 7,12 | 118,896 | 103 | 1066 | 0 | 157 |  | 0/0 | 5 + 0 of 5 |
| 7,11 | 368,560 | 234 | 870 | 7 | 385 | yes | 0/0 | 5 + 0 of 5 |
| 7,10 | 171,091 | 135 | 339 | 0 | 74 |  | 0/0 | 5 + 0 of 5 |
| 7,9 | 150,315 | 121 | 191 | 0 | 2 | yes | 0/0 | 5 + 0 of 5 |
| 7,8 | 186,527 | 143 | 382 | 0 | 10 | yes | 0/0 | 5 + 0 of 5 |
| 7,7 | 203,739 | 146 | 454 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 7,6 | 64,733 | 78 | 1136 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 7,5 | 139,372 | 111 | 411 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 7,4 | 530,253 | 362 | 939 | 61 | 1506 |  | 0/0 | 5 + 0 of 5 |
| 7,3 | 581,251 | 482 | 1322 | 2 | 3186 |  | 0/0 | 5 + 0 of 5 |
| 7,2 | 46,558 | 96 | 60 | 0 | 1 | yes | 0/0 | 1 + 4 of 5 |
| 7,1 | 0 | 124 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 7,0 | 0 | 116 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 8,0 | 0 | 246 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 8,1 | 1,154 | 132 | 0 | 0 | 0 | yes | 0/0 | 3 + 2 of 5 |
| 8,2 | 78,487 | 107 | 62 | 0 | 108 | yes | 0/0 | 1 + 4 of 5 |
| 8,3 | 560,477 | 447 | 1097 | 5 | 3165 |  | 0/0 | 5 + 0 of 5 |
| 8,4 | 512,890 | 419 | 1244 | 17 | 2583 |  | 0/0 | 5 + 0 of 5 |
| 8,5 | 57,470 | 79 | 114 | 0 | 9 |  | 0/0 | 5 + 0 of 5 |
| 8,6 | 74,258 | 89 | 134 | 0 | 8 |  | 0/0 | 5 + 0 of 5 |
| 8,7 | 186,820 | 133 | 200 | 0 | 16 | yes | 0/0 | 5 + 0 of 5 |
| 8,8 | 128,381 | 104 | 349 | 0 | 6 | yes | 0/0 | 5 + 0 of 5 |
| 8,9 | 115,913 | 109 | 267 | 0 | 5 |  | 0/0 | 5 + 0 of 5 |
| 8,10 | 352,813 | 282 | 641 | 9 | 237 |  | 2/2 | 5 + 0 of 5 |
| 8,11 | 376,507 | 381 | 1316 | 33 | 592 | yes | 5/5 | 5 + 0 of 5 |
| 8,12 | 334,849 | 254 | 700 | 22 | 99 | yes | 18/18 | 5 + 0 of 5 |
| 8,13 | 119,841 | 101 | 1110 | 0 | 18 |  | 0/0 | 5 + 0 of 5 |
| 8,14 | 64,905 | 76 | 583 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 8,15 | 57,692 | 73 | 7 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 9,16 | 86,673 | 89 | 8 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 9,15 | 51,671 | 82 | 555 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 9,14 | 105,921 | 94 | 1070 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 9,13 | 154,311 | 110 | 441 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 9,12 | 195,569 | 207 | 410 | 12 | 70 | yes | 1/1 | 5 + 0 of 5 |
| 9,11 | 279,948 | 239 | 569 | 16 | 108 |  | 1/1 | 5 + 0 of 5 |
| 9,10 | 174,089 | 152 | 256 | 2 | 56 |  | 0/0 | 5 + 0 of 5 |
| 9,9 | 137,032 | 133 | 345 | 0 | 11 |  | 0/0 | 5 + 0 of 5 |
| 9,8 | 110,678 | 106 | 277 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 9,7 | 163,355 | 121 | 203 | 0 | 6 | yes | 0/0 | 5 + 0 of 5 |
| 9,6 | 59,269 | 76 | 119 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 9,5 | 112,519 | 112 | 224 | 4 | 1 |  | 1/1 | 5 + 0 of 5 |
| 9,4 | 676,891 | 605 | 1426 | 168 | 3319 |  | 45/45 | 5 + 0 of 5 |
| 9,3 | 587,148 | 496 | 1385 | 13 | 3384 |  | 0/0 | 5 + 0 of 5 |
| 9,2 | 365,830 | 332 | 516 | 34 | 1175 | yes | 0/0 | 3 + 2 of 5 |
| 9,1 | 4,412 | 96 | 0 | 0 | 0 | yes | 0/0 | 1 + 4 of 5 |
| 9,0 | 0 | 259 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 10,0 | 6,192 | 113 | 0 | 0 | 0 | yes | 0/0 | 1 + 4 of 5 |
| 10,1 | 239,036 | 248 | 197 | 1 | 364 | yes | 0/0 | 2 + 3 of 5 |
| 10,2 | 397,401 | 370 | 470 | 4 | 1106 | yes | 0/0 | 4 + 1 of 5 |
| 10,3 | 538,722 | 418 | 1136 | 2 | 2634 |  | 0/0 | 5 + 0 of 5 |
| 10,4 | 536,911 | 430 | 1123 | 4 | 2783 |  | 0/0 | 5 + 0 of 5 |
| 10,5 | 88,558 | 87 | 189 | 1 | 1 |  | 0/0 | 5 + 0 of 5 |
| 10,6 | 149,467 | 112 | 224 | 0 | 10 | yes | 0/0 | 5 + 0 of 5 |
| 10,7 | 150,777 | 104 | 249 | 0 | 11 | yes | 0/0 | 5 + 0 of 5 |
| 10,8 | 168,587 | 134 | 299 | 0 | 7 |  | 0/0 | 5 + 0 of 5 |
| 10,9 | 193,459 | 181 | 239 | 0 | 2 |  | 0/0 | 5 + 0 of 5 |
| 10,10 | 77,933 | 82 | 215 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 10,11 | 60,029 | 102 | 180 | 0 | 8 |  | 0/0 | 5 + 0 of 5 |
| 10,12 | 148,949 | 123 | 321 | 0 | 30 |  | 0/0 | 5 + 0 of 5 |
| 10,13 | 196,706 | 136 | 416 | 0 | 7 |  | 0/0 | 5 + 0 of 5 |
| 10,14 | 163,490 | 105 | 460 | 0 | 7 | yes | 0/0 | 5 + 0 of 5 |
| 10,15 | 109,424 | 99 | 1079 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 10,16 | 33,978 | 75 | 537 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 10,17 | 32,768 | 64 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 11,18 | 32,768 | 64 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 11,17 | 32,768 | 64 | 542 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 11,16 | 61,714 | 69 | 1146 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 11,15 | 130,059 | 87 | 402 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 11,14 | 221,366 | 193 | 346 | 2 | 3 | yes | 0/0 | 5 + 0 of 5 |
| 11,13 | 162,245 | 133 | 392 | 0 | 45 |  | 0/0 | 5 + 0 of 5 |
| 11,12 | 97,483 | 88 | 290 | 0 | 7 |  | 0/0 | 5 + 0 of 5 |
| 11,11 | 82,042 | 88 | 208 | 0 | 4 |  | 0/0 | 5 + 0 of 5 |
| 11,10 | 107,159 | 93 | 260 | 0 | 7 |  | 0/0 | 5 + 0 of 5 |
| 11,9 | 72,050 | 89 | 177 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 11,8 | 307,515 | 214 | 301 | 2 | 204 | yes | 2/2 | 5 + 0 of 5 |
| 11,7 | 275,361 | 164 | 412 | 18 | 275 | yes | 2/2 | 5 + 0 of 5 |
| 11,6 | 220,720 | 140 | 284 | 0 | 10 | yes | 0/0 | 5 + 0 of 5 |
| 11,5 | 284,825 | 172 | 340 | 5 | 180 | yes | 3/3 | 5 + 0 of 5 |
| 11,4 | 558,729 | 449 | 1363 | 21 | 3140 | yes | 0/0 | 5 + 0 of 5 |
| 11,3 | 574,302 | 475 | 1434 | 6 | 3243 |  | 0/0 | 5 + 0 of 5 |
| 11,2 | 531,066 | 469 | 829 | 47 | 1990 | yes | 1/1 | 5 + 0 of 5 |
| 11,1 | 332,268 | 409 | 0 | 0 | 639 |  | 0/0 | 5 + 0 of 5 |
| 11,0 | 151,586 | 259 | 0 | 0 | 152 | yes | 0/0 | 4 + 1 of 5 |
| 12,0 | 160,232 | 208 | 0 | 0 | 105 | yes | 0/0 | 5 + 0 of 5 |
| 12,1 | 260,903 | 303 | 0 | 0 | 437 | yes | 0/0 | 5 + 0 of 5 |
| 12,2 | 401,544 | 313 | 537 | 2 | 1214 | yes | 0/0 | 5 + 0 of 5 |
| 12,3 | 489,390 | 373 | 1262 | 3 | 1915 | yes | 1/1 | 5 + 0 of 5 |
| 12,4 | 291,336 | 175 | 273 | 0 | 35 | yes | 0/0 | 5 + 0 of 5 |
| 12,5 | 384,923 | 259 | 475 | 32 | 630 | yes | 12/12 | 5 + 0 of 5 |
| 12,6 | 431,990 | 320 | 689 | 59 | 1259 | yes | 16/16 | 5 + 0 of 5 |
| 12,7 | 586,551 | 494 | 1162 | 145 | 2301 | yes | 47/47 | 5 + 0 of 5 |
| 12,8 | 319,551 | 230 | 770 | 12 | 282 | yes | 1/1 | 5 + 0 of 5 |
| 12,9 | 71,659 | 91 | 212 | 1 | 8 | yes | 0/0 | 5 + 0 of 5 |
| 12,10 | 83,362 | 90 | 232 | 1 | 7 |  | 0/0 | 5 + 0 of 5 |
| 12,11 | 95,374 | 112 | 389 | 0 | 17 |  | 0/0 | 5 + 0 of 5 |
| 12,12 | 213,182 | 221 | 892 | 20 | 248 |  | 4/4 | 5 + 0 of 5 |
| 12,13 | 348,223 | 379 | 447 | 16 | 241 |  | 42/42 | 5 + 0 of 5 |
| 12,14 | 143,480 | 134 | 611 | 3 | 78 |  | 2/2 | 5 + 0 of 5 |
| 12,15 | 176,314 | 146 | 321 | 0 | 14 |  | 0/0 | 5 + 0 of 5 |
| 12,16 | 142,475 | 100 | 403 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 12,17 | 61,714 | 69 | 1153 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 12,18 | 87,595 | 88 | 526 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 12,19 | 51,785 | 74 | 9 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 13,20 | 32,768 | 64 | 0 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 13,19 | 32,768 | 64 | 516 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 13,18 | 88,916 | 104 | 1131 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 13,17 | 273,215 | 155 | 561 | 0 | 36 |  | 0/0 | 5 + 0 of 5 |
| 13,16 | 192,980 | 138 | 438 | 1 | 218 |  | 0/0 | 5 + 0 of 5 |
| 13,15 | 159,173 | 124 | 378 | 10 | 37 | yes | 1/1 | 5 + 0 of 5 |
| 13,14 | 337,159 | 297 | 893 | 23 | 244 | yes | 5/5 | 5 + 0 of 5 |
| 13,13 | 229,954 | 249 | 594 | 9 | 114 |  | 3/3 | 5 + 0 of 5 |
| 13,12 | 167,553 | 147 | 401 | 13 | 57 |  | 3/3 | 5 + 0 of 5 |
| 13,11 | 269,089 | 229 | 752 | 27 | 334 |  | 8/8 | 5 + 0 of 5 |
| 13,10 | 105,948 | 108 | 479 | 5 | 131 |  | 0/0 | 5 + 0 of 5 |
| 13,9 | 101,389 | 106 | 490 | 0 | 25 |  | 0/0 | 5 + 0 of 5 |
| 13,8 | 262,061 | 203 | 616 | 6 | 22 |  | 0/0 | 5 + 0 of 5 |
| 13,7 | 601,236 | 443 | 959 | 118 | 1871 |  | 34/34 | 5 + 0 of 5 |
| 13,6 | 688,185 | 555 | 1265 | 186 | 3001 | yes | 53/53 | 5 + 0 of 5 |
| 13,5 | 499,807 | 405 | 833 | 85 | 1841 | yes | 33/33 | 5 + 0 of 5 |
| 13,4 | 134,281 | 101 | 360 | 0 | 2 | yes | 0/0 | 5 + 0 of 5 |
| 13,3 | 232,896 | 147 | 263 | 0 | 10 | yes | 0/0 | 5 + 0 of 5 |
| 13,2 | 94,188 | 94 | 36 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 13,1 | 141,315 | 163 | 0 | 0 | 152 | yes | 0/0 | 5 + 0 of 5 |
| 14,1 | 55,802 | 95 | 0 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 14,2 | 47,833 | 82 | 0 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 14,3 | 140,733 | 92 | 93 | 0 | 8 |  | 0/0 | 5 + 0 of 5 |
| 14,4 | 163,550 | 137 | 400 | 0 | 9 | yes | 0/0 | 5 + 0 of 5 |
| 14,5 | 452,685 | 325 | 798 | 79 | 1248 | yes | 25/25 | 5 + 0 of 5 |
| 14,6 | 654,746 | 575 | 1197 | 185 | 2735 |  | 61/61 | 5 + 0 of 5 |
| 14,7 | 393,047 | 337 | 498 | 25 | 460 |  | 31/31 | 5 + 0 of 5 |
| 14,8 | 154,252 | 213 | 526 | 11 | 156 |  | 1/1 | 5 + 0 of 5 |
| 14,9 | 117,079 | 99 | 698 | 0 | 71 |  | 0/0 | 5 + 0 of 5 |
| 14,10 | 307,087 | 307 | 1112 | 46 | 741 | yes | 10/10 | 5 + 0 of 5 |
| 14,11 | 165,282 | 123 | 360 | 7 | 338 |  | 2/2 | 5 + 0 of 5 |
| 14,12 | 106,272 | 87 | 183 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 14,13 | 82,414 | 92 | 182 | 0 | 10 |  | 0/0 | 5 + 0 of 5 |
| 14,14 | 159,407 | 127 | 334 | 4 | 268 |  | 0/0 | 5 + 0 of 5 |
| 14,15 | 286,586 | 252 | 690 | 38 | 363 | yes | 7/7 | 5 + 0 of 5 |
| 14,16 | 206,689 | 124 | 500 | 1 | 208 | yes | 0/0 | 5 + 0 of 5 |
| 14,17 | 213,815 | 139 | 340 | 0 | 5 | yes | 0/0 | 5 + 0 of 5 |
| 14,18 | 259,948 | 140 | 509 | 0 | 21 | yes | 0/0 | 5 + 0 of 5 |
| 14,19 | 60,302 | 69 | 1186 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 14,20 | 32,768 | 64 | 613 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 15,21 | 32,768 | 64 | 1236 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 15,20 | 36,544 | 65 | 1832 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 15,19 | 290,632 | 166 | 676 | 0 | 26 | yes | 0/0 | 5 + 0 of 5 |
| 15,18 | 129,071 | 134 | 420 | 0 | 8 | yes | 0/0 | 5 + 0 of 5 |
| 15,17 | 80,051 | 89 | 192 | 0 | 2 |  | 0/0 | 5 + 0 of 5 |
| 15,16 | 236,196 | 159 | 269 | 1 | 15 |  | 0/0 | 5 + 0 of 5 |
| 15,15 | 148,791 | 136 | 240 | 1 | 9 |  | 0/0 | 5 + 0 of 5 |
| 15,14 | 116,214 | 89 | 199 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 15,13 | 57,505 | 80 | 105 | 0 | 8 |  | 0/0 | 5 + 0 of 5 |
| 15,12 | 111,115 | 111 | 217 | 2 | 10 |  | 0/0 | 5 + 0 of 5 |
| 15,11 | 228,265 | 172 | 367 | 15 | 212 |  | 2/2 | 5 + 0 of 5 |
| 15,10 | 268,850 | 212 | 704 | 32 | 732 | yes | 3/3 | 5 + 0 of 5 |
| 15,9 | 419,366 | 370 | 1208 | 56 | 1360 |  | 9/9 | 5 + 0 of 5 |
| 15,8 | 313,211 | 297 | 753 | 42 | 829 |  | 6/6 | 5 + 0 of 5 |
| 15,7 | 328,502 | 357 | 401 | 38 | 437 |  | 4/4 | 5 + 0 of 5 |
| 15,6 | 574,249 | 528 | 1106 | 146 | 2034 |  | 43/43 | 5 + 0 of 5 |
| 15,5 | 489,097 | 404 | 983 | 102 | 1911 | yes | 28/28 | 5 + 0 of 5 |
| 15,4 | 194,345 | 127 | 263 | 0 | 12 |  | 0/0 | 5 + 0 of 5 |
| 15,3 | 133,377 | 95 | 18 | 0 | 1 | yes | 0/0 | 5 + 0 of 5 |
| 15,2 | 88,363 | 105 | 0 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 16,2 | 56,753 | 96 | 15 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 16,3 | 34,156 | 65 | 1009 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 16,4 | 207,550 | 135 | 715 | 0 | 3 | yes | 0/0 | 5 + 0 of 5 |
| 16,5 | 204,343 | 151 | 461 | 5 | 291 | yes | 0/0 | 5 + 0 of 5 |
| 16,6 | 423,884 | 403 | 541 | 38 | 1148 |  | 5/5 | 5 + 0 of 5 |
| 16,7 | 435,876 | 483 | 916 | 52 | 1493 |  | 24/24 | 5 + 0 of 5 |
| 16,8 | 54,165 | 68 | 83 | 6 | 127 |  | 2/2 | 0 + 0 of 0 |
| 16,9 | 41,288 | 47 | 14 | 5 | 112 |  | 0/0 | 0 + 0 of 0 |
| 16,10 | 352,177 | 311 | 706 | 49 | 577 | yes | 7/7 | 5 + 0 of 5 |
| 16,11 | 280,156 | 208 | 459 | 14 | 391 | yes | 2/2 | 5 + 0 of 5 |
| 16,12 | 167,177 | 174 | 342 | 12 | 300 |  | 2/2 | 5 + 0 of 5 |
| 16,13 | 94,619 | 107 | 153 | 1 | 0 |  | 0/0 | 5 + 0 of 5 |
| 16,14 | 67,952 | 85 | 113 | 0 | 7 |  | 0/0 | 5 + 0 of 5 |
| 16,15 | 198,121 | 137 | 271 | 0 | 15 |  | 0/0 | 5 + 0 of 5 |
| 16,16 | 177,652 | 116 | 265 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 16,17 | 114,587 | 97 | 292 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 16,18 | 122,655 | 101 | 283 | 0 | 8 | yes | 0/0 | 5 + 0 of 5 |
| 16,19 | 157,873 | 94 | 1088 | 0 | 16 | yes | 0/0 | 5 + 0 of 5 |
| 16,20 | 84,007 | 96 | 767 | 0 | 4 |  | 0/0 | 5 + 0 of 5 |
| 16,21 | 54,549 | 77 | 44 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 17,20 | 32,768 | 64 | 361 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 17,19 | 67,565 | 72 | 1048 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 17,18 | 129,430 | 83 | 959 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 17,17 | 205,614 | 126 | 314 | 2 | 15 |  | 0/0 | 5 + 0 of 5 |
| 17,16 | 74,740 | 76 | 383 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 17,15 | 138,791 | 140 | 298 | 0 | 45 |  | 0/0 | 5 + 0 of 5 |
| 17,14 | 227,008 | 164 | 273 | 0 | 21 |  | 0/0 | 5 + 0 of 5 |
| 17,13 | 122,111 | 123 | 149 | 2 | 8 |  | 0/0 | 5 + 0 of 5 |
| 17,12 | 79,565 | 93 | 155 | 1 | 75 |  | 0/0 | 5 + 0 of 5 |
| 17,11 | 98,784 | 97 | 168 | 0 | 7 |  | 0/0 | 5 + 0 of 5 |
| 17,10 | 130,253 | 116 | 212 | 2 | 2 |  | 0/0 | 5 + 0 of 5 |
| 17,9 | 7,733 | 12 | 6 | 0 | 0 |  | 0/0 | 0 + 0 of 0 |
| 17,8 | 20,388 | 22 | 9 | 0 | 15 |  | 0/0 | 0 + 0 of 0 |
| 17,7 | 385,915 | 345 | 876 | 45 | 1075 |  | 33/33 | 5 + 0 of 5 |
| 17,6 | 283,041 | 256 | 448 | 11 | 275 | yes | 4/4 | 5 + 0 of 5 |
| 17,5 | 131,097 | 122 | 354 | 0 | 9 | yes | 0/0 | 5 + 0 of 5 |
| 17,4 | 121,923 | 99 | 1078 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 17,3 | 71,457 | 119 | 476 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 18,3 | 83,090 | 100 | 43 | 0 | 42 | yes | 0/0 | 5 + 0 of 5 |
| 18,4 | 136,961 | 105 | 1231 | 0 | 3 | yes | 0/0 | 5 + 0 of 5 |
| 18,5 | 199,617 | 128 | 1151 | 0 | 9 | yes | 0/0 | 5 + 0 of 5 |
| 18,6 | 278,715 | 229 | 974 | 0 | 799 | yes | 0/0 | 5 + 0 of 5 |
| 18,7 | 400,584 | 376 | 1034 | 38 | 1113 |  | 22/22 | 5 + 0 of 5 |
| 18,8 | 225,458 | 197 | 738 | 9 | 461 | yes | 2/2 | 4 + 0 of 4 |
| 18,9 | 187,747 | 188 | 757 | 6 | 114 | yes | 2/2 | 4 + 0 of 4 |
| 18,10 | 203,342 | 170 | 368 | 7 | 48 | yes | 1/1 | 5 + 0 of 5 |
| 18,11 | 110,858 | 90 | 251 | 0 | 18 |  | 0/0 | 5 + 0 of 5 |
| 18,12 | 91,500 | 93 | 142 | 0 | 8 |  | 0/0 | 5 + 0 of 5 |
| 18,13 | 231,044 | 144 | 409 | 0 | 7 |  | 0/0 | 5 + 0 of 5 |
| 18,14 | 127,346 | 122 | 229 | 3 | 0 |  | 0/0 | 5 + 0 of 5 |
| 18,15 | 81,567 | 105 | 901 | 0 | 26 |  | 0/0 | 5 + 0 of 5 |
| 18,16 | 118,220 | 111 | 299 | 4 | 5 |  | 0/0 | 5 + 0 of 5 |
| 18,17 | 236,562 | 139 | 870 | 0 | 1 | yes | 0/0 | 5 + 0 of 5 |
| 18,18 | 92,766 | 92 | 1093 | 0 | 2 |  | 0/0 | 5 + 0 of 5 |
| 18,19 | 105,795 | 98 | 192 | 0 | 47 |  | 0/0 | 5 + 0 of 5 |
| 19,18 | 32,768 | 64 | 1383 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 19,17 | 83,712 | 82 | 1679 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 19,16 | 160,039 | 100 | 953 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 19,15 | 97,838 | 103 | 479 | 0 | 4 | yes | 0/0 | 5 + 0 of 5 |
| 19,14 | 91,109 | 82 | 273 | 0 | 4 | yes | 0/0 | 5 + 0 of 5 |
| 19,13 | 124,819 | 111 | 445 | 0 | 16 |  | 0/0 | 5 + 0 of 5 |
| 19,12 | 112,943 | 100 | 301 | 0 | 1 |  | 0/0 | 5 + 0 of 5 |
| 19,11 | 206,749 | 157 | 339 | 0 | 2 |  | 0/0 | 5 + 0 of 5 |
| 19,10 | 249,947 | 219 | 871 | 8 | 8 | yes | 1/1 | 5 + 0 of 5 |
| 19,9 | 252,781 | 251 | 637 | 22 | 225 |  | 0/0 | 5 + 0 of 5 |
| 19,8 | 301,720 | 328 | 564 | 8 | 493 | yes | 1/1 | 5 + 0 of 5 |
| 19,7 | 275,879 | 274 | 685 | 1 | 378 |  | 0/0 | 5 + 0 of 5 |
| 19,6 | 179,585 | 167 | 498 | 2 | 11 | yes | 2/2 | 5 + 0 of 5 |
| 19,5 | 192,399 | 120 | 1073 | 0 | 9 | yes | 0/0 | 5 + 0 of 5 |
| 19,4 | 93,212 | 118 | 1427 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 20,4 | 105,021 | 96 | 256 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 20,5 | 318,129 | 315 | 737 | 2 | 431 | yes | 2/2 | 5 + 0 of 5 |
| 20,6 | 363,290 | 235 | 926 | 2 | 236 | yes | 0/0 | 5 + 0 of 5 |
| 20,7 | 306,239 | 276 | 982 | 0 | 677 | yes | 0/0 | 5 + 0 of 5 |
| 20,8 | 304,152 | 247 | 769 | 1 | 124 | yes | 1/1 | 5 + 0 of 5 |
| 20,9 | 208,642 | 136 | 431 | 0 | 3 | yes | 0/0 | 5 + 0 of 5 |
| 20,10 | 119,130 | 106 | 345 | 0 | 10 | yes | 0/0 | 5 + 0 of 5 |
| 20,11 | 157,524 | 132 | 382 | 0 | 22 |  | 0/0 | 5 + 0 of 5 |
| 20,12 | 136,960 | 113 | 321 | 0 | 7 | yes | 0/0 | 5 + 0 of 5 |
| 20,13 | 74,428 | 88 | 760 | 2 | 0 |  | 0/0 | 5 + 0 of 5 |
| 20,14 | 87,103 | 116 | 418 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 20,15 | 189,750 | 97 | 770 | 0 | 2 |  | 0/0 | 5 + 0 of 5 |
| 20,16 | 34,886 | 65 | 1406 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 20,17 | 58,386 | 73 | 1213 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 21,16 | 32,768 | 64 | 788 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 21,15 | 48,300 | 67 | 1642 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 21,14 | 203,541 | 118 | 744 | 0 | 34 | yes | 0/0 | 5 + 0 of 5 |
| 21,13 | 156,083 | 143 | 470 | 0 | 3 |  | 0/0 | 5 + 0 of 5 |
| 21,12 | 141,079 | 128 | 327 | 2 | 11 | yes | 0/0 | 5 + 0 of 5 |
| 21,11 | 173,954 | 147 | 354 | 1 | 132 | yes | 0/0 | 5 + 0 of 5 |
| 21,10 | 125,175 | 120 | 356 | 0 | 19 | yes | 0/0 | 5 + 0 of 5 |
| 21,9 | 194,211 | 142 | 473 | 0 | 70 |  | 0/0 | 5 + 0 of 5 |
| 21,8 | 226,002 | 158 | 464 | 0 | 5 | yes | 0/0 | 5 + 0 of 5 |
| 21,7 | 207,829 | 189 | 1426 | 0 | 56 |  | 0/0 | 5 + 0 of 5 |
| 21,6 | 133,297 | 126 | 1210 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 21,5 | 210,403 | 274 | 488 | 0 | 294 |  | 0/0 | 5 + 0 of 5 |
| 22,5 | 131,090 | 148 | 102 | 0 | 49 |  | 0/0 | 5 + 0 of 5 |
| 22,6 | 109,485 | 127 | 1139 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 22,7 | 267,907 | 159 | 812 | 0 | 8 | yes | 0/0 | 5 + 0 of 5 |
| 22,8 | 262,140 | 305 | 545 | 2 | 125 | yes | 0/0 | 5 + 0 of 5 |
| 22,9 | 277,474 | 333 | 497 | 3 | 240 | yes | 0/0 | 5 + 0 of 5 |
| 22,10 | 172,966 | 148 | 329 | 0 | 21 | yes | 0/0 | 5 + 0 of 5 |
| 22,11 | 152,148 | 105 | 533 | 0 | 1 | yes | 0/0 | 5 + 0 of 5 |
| 22,12 | 276,750 | 217 | 485 | 0 | 109 | yes | 0/0 | 5 + 0 of 5 |
| 22,13 | 183,526 | 137 | 415 | 1 | 24 | yes | 0/0 | 5 + 0 of 5 |
| 22,14 | 128,780 | 146 | 1116 | 0 | 68 | yes | 0/0 | 5 + 0 of 5 |
| 22,15 | 72,069 | 101 | 795 | 0 | 2 | yes | 0/0 | 5 + 0 of 5 |
| 23,15 | 32,768 | 64 | 1312 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 23,14 | 32,768 | 64 | 1543 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 23,13 | 102,563 | 98 | 1100 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 23,12 | 205,408 | 148 | 527 | 1 | 29 |  | 0/0 | 5 + 0 of 5 |
| 23,11 | 121,618 | 91 | 381 | 0 | 10 | yes | 0/0 | 5 + 0 of 5 |
| 23,10 | 265,487 | 269 | 727 | 0 | 134 |  | 0/0 | 5 + 0 of 5 |
| 23,9 | 245,101 | 355 | 590 | 1 | 279 |  | 0/0 | 4 + 1 of 5 |
| 23,8 | 225,580 | 228 | 484 | 2 | 134 | yes | 0/0 | 5 + 0 of 5 |
| 23,7 | 173,116 | 120 | 987 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 23,6 | 32,818 | 64 | 637 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 24,6 | 32,816 | 64 | 97 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 24,7 | 67,806 | 112 | 1106 | 0 | 6 | yes | 0/0 | 5 + 0 of 5 |
| 24,8 | 222,726 | 149 | 548 | 0 | 27 | yes | 0/0 | 5 + 0 of 5 |
| 24,9 | 121,628 | 191 | 507 | 1 | 73 |  | 0/0 | 3 + 2 of 5 |
| 24,10 | 267,403 | 340 | 1246 | 1 | 140 |  | 0/0 | 4 + 1 of 5 |
| 24,11 | 135,813 | 130 | 626 | 2 | 0 |  | 0/0 | 5 + 0 of 5 |
| 24,12 | 114,752 | 93 | 1307 | 0 | 0 | yes | 0/0 | 4 + 1 of 5 |
| 24,13 | 35,660 | 81 | 1243 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 24,14 | 32,768 | 64 | 1121 | 0 | 0 |  | 0/0 | 5 + 0 of 5 |
| 25,13 | 52,660 | 74 | 723 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 25,12 | 124,254 | 118 | 902 | 0 | 14 |  | 0/0 | 5 + 0 of 5 |
| 25,11 | 305,288 | 304 | 1006 | 0 | 360 |  | 0/0 | 5 + 0 of 5 |
| 25,10 | 257,472 | 343 | 837 | 1 | 174 | yes | 0/0 | 4 + 1 of 5 |
| 25,9 | 128,608 | 191 | 811 | 0 | 3 | yes | 0/0 | 4 + 1 of 5 |
| 25,8 | 181,912 | 134 | 1108 | 0 | 5 | yes | 0/0 | 5 + 0 of 5 |
| 25,7 | 64,025 | 112 | 664 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 26,7 | 73,096 | 121 | 210 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 26,8 | 93,025 | 138 | 1010 | 0 | 10 | yes | 0/0 | 5 + 0 of 5 |
| 26,9 | 287,177 | 175 | 656 | 0 | 16 | yes | 0/0 | 5 + 0 of 5 |
| 26,10 | 333,421 | 381 | 447 | 0 | 408 |  | 0/0 | 5 + 0 of 5 |
| 26,11 | 157,778 | 203 | 862 | 0 | 73 | yes | 0/0 | 5 + 0 of 5 |
| 26,12 | 72,970 | 89 | 72 | 0 | 8 | yes | 0/0 | 5 + 0 of 5 |
| 27,11 | 215,557 | 248 | 81 | 0 | 263 |  | 0/0 | 5 + 0 of 5 |
| 27,10 | 203,397 | 272 | 845 | 0 | 264 | yes | 0/0 | 5 + 0 of 5 |
| 27,9 | 210,773 | 148 | 1005 | 0 | 2 | yes | 0/0 | 5 + 0 of 5 |
| 27,8 | 141,982 | 129 | 628 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 28,8 | 101,065 | 111 | 67 | 0 | 0 | yes | 0/0 | 5 + 0 of 5 |
| 28,9 | 124,021 | 123 | 594 | 0 | 1 | yes | 0/0 | 5 + 0 of 5 |
| 28,10 | 105,885 | 134 | 181 | 0 | 108 | yes | 0/0 | 5 + 0 of 5 |

</details>
