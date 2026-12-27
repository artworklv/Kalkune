# Artefacts of places: wires, crossings, doors, roofs, the sky

Date: 2026-12-27. Pull request: [27](https://github.com/edgarMeinart/Kalkune/pull/27)

## What changes

In the pictures the left side is before, the right side after.

- **Power lines are lines.** Before, each wire that is far away was a row of dots that crawled when you moved.
- **Level crossings and old yards have no teeth.** Before, dark triangles of old asphalt lay in the new asphalt beside the rails at 7 crossings, and 5 old yards ended in teeth of 1 to 2 m on the grass.
- **No bright lines behind shut doors.** Before, a lamp of the next room shone through the gap of 1 cm round the leaf and drew a bright angle on the wall of the hall. The old game has this too.
- **No noise on doors in the light of the torch.** Before, doors and some ceilings were covered with black dots when your torch or a shot lit them.
- **No pale splinters in the yard of the garages.**
- **Roofs of corrugated sheets do not flicker** when they are far away.
- **The sky:** rain clouds hide the stars and the moon. The moon has its seas; before, it was a flat white disc. Its size is that of the old game.
- **The lights of the town beyond the river** burn with their full strength. Before, they were too weak and went out when you came nearer than 220 m.
- Beams of wood have no scratches of light on the side that faces away from the lamp.

## Causes

- **Wires.** The shader makes a thin wire one pixel wide with `PROJECTION_MATRIX[1][1]`. In the web renderer the picture is upside down, so this number is negative there and the width was 0. The sign made the lights of the town weak in the same way. A wire that is wider on the screen than in reality is now paler, so it goes away in the distance. Also, the wires of the streets had the normals of a box, not from the axis to the edge; now `things.js` computes them.
- **Crossings and yards.** The measured roads replace the old ground triangle by triangle. What stays has the shape of the large old triangles. An island of old asphalt between the new asphalt and the rails is now new asphalt, and the edge of an old yard is cut as the edge of the site is (`roadEdge.js`).
- **Doors.** The leaf is smaller than the hole in the wall. Each door now has a rim that is only in the shadow of the lamps (16 triangles for each door, not drawn on the screen).
- **Torch.** The light of a torch stays in its room, and the shader reads the room from a map with cells of 5 cm. The face of a door lies exactly on the border of two cells, so each pixel took one or the other. The shader now reads the cell 5 mm in front of the face.
- **Splinters.** The measured roads leave small rests of their ground beside the old yard; `scraps` gives them now the ground on which they lie.
- **Roofs.** A wave of 15 cm is smaller than a pixel far away, so each pixel took the normal of a random side. The normal now becomes flat there. The sheets of two garages have a step of 4 cm, and the black inside under the higher one was a row of dashes: a hem closes it (560 triangles).
- **Sky.** The stars and the moon were added over the clouds without the cover of the clouds.

## Files

`web/src/territory/roadEdge.js`, `siteRoads.js`, `tile.js`, `things.js`, `web/src/site.js`, `web/src/lamps.js`, `game/world/lamp_rules.gdshaderinc` (made by `tools/lamp_rules.mjs`), `game/world/site.gd`, `site.gdshaderinc`, `lamplight.gdshaderinc`, `light.gdshaderinc`, `game/environment/sky.gdshader`, `game/territory/materials.gd`, `town.gdshaderinc`, `city.gdshaderinc`; tests `web/test/roadEdge.test.mjs`, `web/test/things.test.mjs`, `web/test/rims.test.mjs` (new), `web/test/projection.test.mjs` (new).

## Checks

- Each fault was made to come at will in a build of `main` and looked for again at the same place, hour and weather in this branch (Chromium, 1280 × 720, RTX 4060): the pictures below.
- Worker tests: 78 pass. New: the rim covers the gap of a door on each side; no shader uses the sign of the projection for a size; the splinters get the ground on which they lie; the normals of a wire point away from its axis.
- Godot: site 32 checks, lamps, environment and territory pass on this machine; the full `tools/check.sh` runs in the CI.
- The old asphalt costs the worker of a tile 0 to 130 ms more, only for the tiles that have such a yard or crossing (tile 17, 7: 256 ms before, 346 ms after). The frame does not wait for the worker.
- Frame time, median / p95 of 250 frames, `tools/speed.mjs`, main and this branch in turn on the same machine. The branch is not slower.

| Place | Main, runs 1, 2, 3 | This branch, runs 1, 2, 3 |
| --- | --- | --- |
| Yard, noon | 6.4 / 7.8, 6.3 / 7.8, 7.2 / 8.7 ms | 6.3 / 8.1, 6.3 / 7.2, 6.5 / 8.0 ms |
| Yard, night | 8.7 / 9.8, 8.6 / 9.9, 9.4 / 11.3 ms | 8.6 / 9.6, 8.6 / 10.3, 8.7 / 10.1 ms |
| Flat, night | 7.3 / 8.6, 7.2 / 8.5, 8.8 / 10.1 ms | 7.2 / 8.6, 7.2 / 9.0, 7.3 / 8.7 ms |

- `lamps site territory` in one run gives 3 failed checks of `test_site.gd` on this machine, with the same numbers on `main`; `site` and `site territory` pass.

## Pictures

A level crossing in Kalkūni:

![](img/2026-12-27-artefacts-places/crossing.webp)

An old yard from above:

![](img/2026-12-27-artefacts-places/yard.webp)

Wires of a street: before, after, the old game. The old game has the width of 1 pixel and the full black; here a far wire is also paler:

![](img/2026-12-27-artefacts-places/wires.webp)

A hall in the evening, the lamps of the next rooms are on:

![](img/2026-12-27-artefacts-places/doors.webp)

The basement of house 16 in the light of the torch, the same place:

![](img/2026-12-27-artefacts-places/torch.webp)

The yard of the garages:

![](img/2026-12-27-artefacts-places/splinters.webp)

Roofs of the garages:

![](img/2026-12-27-artefacts-places/roof.webp)

A night with rain:

![](img/2026-12-27-artefacts-places/rain.webp)

The moon:

![](img/2026-12-27-artefacts-places/moon.webp)
