# The tiles of the territory

The map outside the site is 370 tiles of 256 m. The build tools of the old game (`kalkune-16`) make them; the host of the
game serves them. This repository only reads them (HTTP `GET`). It has no copy of the files, only their index.

## Files

| File | Address | Contents |
| --- | --- | --- |
| `t_<i>_<j>.glb` | `<host>/<version>/` | The base tile: ground, placeholder houses, trees, posts. `version` is in `models/town_meta.json`. |
| `d_<i>_<j>.glb` | `<host>/files/d_<i>_<j>.<hash>.glb` | The detail layer: open houses, measured roads, fences, things of the yards. |
| `n_<house>_<n>.glb` | the same | One interior of an open house. |
| `w_<i>_<j>.glb` | the same | The waters with their beds. |
| `parts`, `far`, `city`, `site` | `models/` | Materials and parts, the far layer, the city on the other bank, the measured roads of the site. |

`web/tiles.json` is the index: `host`, and for each file the first 16 digits of its SHA-256 and its size. It is a part of
`tileWorker.js`: a page that a player opened before a release goes on with the files that fit it.

## Update after a release of tiles of the old game

1. The release of the old game must be live: its tool sends the files before the merge.
2. Copy the index: `cp ../kalkune-16/web/tiles.json web/tiles.json`. Do not edit it.
3. Take the catalogs of the same commit (`detail.json`, `water.json`, `town_meta.json` and the `town_*`, `detail_parts`, `site_roads` models): `tools/models.mjs snapshot <web/public of kalkune-16>`, then `tools/models.mjs push`.
4. `tools/models.mjs native`, then `tools/check.sh`. A new material needs a line in `web/src/territory/materials.js`: a test tells you.
5. `tools/tour.mjs` visits all tiles in the web build.

The index and the catalogs must be of one commit. If they are not, a tile shows its simple houses and the console says why.

## Tools

- `tools/tiles.mjs [name …]` writes what the worker answers to `build/tile/` for the editor and the tests: `parts`, `far`, `city`, `site`, `tile/16_7`, `chunk/4891_0`. Without a name: the small set that the tests use. The files from the host stay in `build/town/`. `TILES=<directory>` takes them from a local copy with the same layout; a `tiles.json` in it is the index of that copy (a build that is not released yet: its catalogs must be in `models/`).
- `tools/tour.mjs --profile <directory> [--tiles <directory>] [--only 16,7]` opens `build/web` in Chromium and visits all tiles: each one loads, and a falling player meets the ground at up to 5 points. It also goes into each interior. It writes `build/tour.json` and a table.
- The page with `?tiles=<address>` takes the streamed files from another host. With `?debug` it has the commands of `game/territory/tour.gd`.
- `tools/walk.mjs <plan.json> <out.json>` plays a block of houses or a junction without a window and writes the faults that a player meets: see "The bot".

## The bot

`tools/walk.mjs` is for the makers of the models: does a player come from the road to the door, through the rooms, along the street? It needs `tools/models.mjs native`
and takes the tiles as `tools/tiles.mjs`. A block of 25 houses takes less than a minute. The head of the file has the format of the plan and of the answer.

- The player, his keys, the doors, gates, switches and holes are those of the game (`game/tests/walk/`). Godot runs with `--fixed-fps 60`: each frame is one step of the physics, so the walk is that of the game, only faster.
- `way.gd` finds the way: the body of the player goes from cell to cell over the real collision. It climbs an edge of 0.20 m and not of 0.21 m, and it goes through a gap of 0.61 m: `test_way.gd` compares this with the player. There are no jumps, so "no way" means that a person has to jump or climb.
- A closed gate is no fault: the bot opens it. A closed leaf that does not open is one. A place in the yard without ground is a fault too.
- A search that fails goes back from the door to the end of its yard. `at` of the fault is the place where the way from the road ends.
- Indoors he closes a door that stands before another one. A room is a fault only when he does not come in from a place at its door.
- `plant` in the plan puts a fault into the world (`plant.gd`): so you see that the bot finds it.
- An exit code that is not 0 = he did not play the plan (a file is missing, a script error, no end in 20 minutes); the cause is in the output. `WALK_LOG=1` shows the log of Godot.
