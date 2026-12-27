# Artefacts of places: wires, crossings, doors, roofs, the sky

Date: 2026-12-27. Pull request: PR_LINK

## What changes

In all pictures the left side is before, the right side after.

- **Power lines are lines.** Before, each wire that is far away was a row of dots that crawled when you moved.
- **Level crossings and old yards have no teeth.** Before, dark triangles of old asphalt lay in the new asphalt beside the rails at 7 crossings, and 5 old yards ended in teeth of 1 to 2 m on the grass.
- **No bright lines behind shut doors.** Before, a lamp of the next room shone through the gap of 1 cm round the leaf and drew a bright angle on the wall of the hall. The old game has this too.
- **No noise on doors in the light of the torch.** Before, doors and some ceilings were covered with black dots when your torch or a shot lit them.
- **No pale splinters in the yard of the garages.**
- **Puddles do not end in straight lines.** Before, a puddle in the yard of the garages stopped at the border of a triangle of the ground, so white polygons lay there in the rain.
- **Roofs of corrugated sheets do not flicker** when they are far away.
- **The sky:** rain clouds hide the stars and the moon. The moon has its seas and its real shape on the screen, not a flat white oval.
- **The lights of the town beyond the river** burn with their full strength. Before, they were too weak and went out when you came nearer than 220 m.
- Beams of wood have no scratches of light on the side that faces away from the lamp.

## Causes

- **Wires.** The shader makes a thin wire one pixel wide with `PROJECTION_MATRIX[1][1]`. In the web renderer the picture is upside down, so this number is negative there and the width was 0. The sign made the lights of the town weak in the same way. Also, the wires of the streets had the normals of a box, not from the axis to the edge; now `things.js` computes them.
- **Crossings and yards.** The measured roads replace the old ground triangle by triangle. What stays has the shape of the large old triangles. An island of old asphalt between the new asphalt and the rails is now new asphalt, and the edge of an old yard is cut as the edge of the site is (`roadEdge.js`).
- **Doors.** The leaf is smaller than the hole in the wall. Each door now has a rim that is only in the shadow of the lamps (16 triangles for each door, not drawn on the screen).
- **Torch.** The light of a torch stays in its room, and the shader reads the room from a map with cells of 5 cm. The face of a door lies exactly on the border of two cells, so each pixel took one or the other. The shader now reads the cell 5 mm in front of the face.
- **Splinters.** The measured roads leave small rests of their ground beside the old yard; `scraps` gives them now the ground on which they lie.
- **Puddles.** Only the asphalt and the dirt held water, and the bare edge of the lawn between them did not.
- **Roofs.** A wave of 15 cm is smaller than a pixel far away, so each pixel took the normal of a random side. The normal now becomes flat there.
- **Sky.** The stars and the moon were added over the clouds without the cover of the clouds.

## Files

`web/src/territory/roadEdge.js`, `siteRoads.js`, `tile.js`, `things.js`, `web/src/site.js`, `web/src/lamps.js`, `game/world/lamp_rules.gdshaderinc` (made by `tools/lamp_rules.mjs`), `game/world/site.gd`, `site.gdshaderinc`, `weather.gdshaderinc`, `lamplight.gdshaderinc`, `light.gdshaderinc`, `game/environment/sky.gdshader`, `game/territory/town.gdshaderinc`, `city.gdshaderinc`; tests `web/test/roadEdge.test.mjs`, `web/test/things.test.mjs`, `web/test/rims.test.mjs` (new), `web/test/projection.test.mjs` (new).

## Checks

CHECKS

## Pictures

PICS
