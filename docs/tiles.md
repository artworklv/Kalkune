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
6. `TILES=<local copy of all tiles> python3 tools/sectors.py` makes `data/sectors.json` again. It stops with an error when a place is not good any more.

The index and the catalogs must be of one commit. If they are not, a tile shows its simple houses and the console says why.

## Tools

- `tools/tiles.mjs [name …]` writes what the worker answers to `build/tile/` for the editor and the tests: `parts`, `far`, `city`, `site`, `tile/16_7`, `chunk/4891_0`. Without a name: the small set that the tests use. The files from the host stay in `build/town/`. `TILES=<directory>` takes them from a local copy with the same layout.
- `TILES=<local copy of all tiles> tools/far_colors.mjs` writes the colours of the far houses (`web/src/territory/farColors.json`, 5 s). Run it when houses change.
- `python3 tools/sectors.py` makes the list of the 29 sectors, their strongpoints and breach places (`data/sectors.json`). `--check` checks the list without the map. `tools/sector_ground.mjs` gives it the ground, the walls, the trees and the waters round each place as the page builds them. The first run takes about 2 minutes, the next one 25 s. It needs Python 3 with NumPy, `models/` and `web/node_modules`.
- `tools/tour.mjs --profile <directory> [--tiles <directory>] [--only 16,7]` opens `build/web` in Chromium and visits all tiles: each one loads, and a falling player meets the ground at up to 5 points. It also goes into each interior. It writes `build/tour.json` and a table.
- The page with `?tiles=<address>` takes the streamed files from another host. With `?debug` it has the commands of `game/territory/tour.gd`.
