# Artefacts: the bank under the bridges, shots at night, the dead without shadows, pages in small windows

Date: 2026-12-27. Pull request: [#36](https://github.com/edgarMeinart/Kalkune/pull/36)

## What changes

In the pictures the left side is before, the right side after.

- **No spikes under the bridges of the Daugava.** Before, dark spikes up to 17 m high stood on the bank under both bridges and at some other waters, with reeds in the air.
- **A flash has no hard disc round it.** Before, the flame of each gun at night stood in a red disc with an edge. The flash of a grenade was a white ball with a hard edge. That ball is only softer now.
- **The hands are not framed in white at each shot at night.** Their edges are dimmer now. A thin rim of light stays, because the flame is 0.4 m from them.
- **The dead of the siege have shadows** in the sun and in the light of the lamps.
- **No black line along the ridge of the garages.**
- **No light lines on beams** that face away from a lamp.
- **The pause menu is in the window** when the window is narrow (it was outside of it) or very flat (its first line was cut).
- **The loadout hides the HUD.** Before, the ammunition and the grenades showed through its numbers.
- **The title of the large map** does not lie over its tabs in a narrow window.
- **No dark trees stand in the fog.** This was so in drizzle, rain, sleet and fog, at the river and far along the roads. These trees were dark and sharp, between trees that the fog hid.

## Causes

- **Spikes.** Some heights of the river beds in the data are those of the bridge: the laser scan saw it from above. A bed lies below the ground. The worker of the tile now looks for corners that are more than 1 m over the ground of the tile. It gives them the height of the ground (`lowerBeds` in `tile.js`), and the reeds too. The corners at the embankment already have the height of the ground, so no crack opens. It costs 7 to 27 ms in the worker, only for tiles with a water.
- **Discs.** The picture of the renderer has sRGB numbers, so light that is added to it is much too strong where it is weak. `to_srgb_step` (`fx/colors.gdshaderinc`) gives the step that the light makes on a dark wall.
- **Hands.** The light of a shot had the same limit for the hands as for a wall 5 m away. A bent surface also takes the roughness of its bend in one pixel, as three.js does. Without it there were white dots.
- **Shadows of the dead.** The option existed, but nothing switched it on.
- **Ridge.** Between two rows of roofs the black inside showed. The high end of each sheet now has a board (4 triangles for a sheet). A sheet that lies under the next one of the same slope has none.
- **Trees in the fog.** The trees and houses of the far city have their own haze, made for 3 to 9 km in clear weather. Some of them stand 200 m from the player. In drizzle and worse weather they now take the fog of the world too (`city_clear`). The lights of the city still shine through it.
- **Beams.** The relief of a face took light from a lamp behind the face. `lamp_surface` had a rule for it, `light()` had not.
- **Pause menu.** The page put it beside the picture of the door, which is not there in a pause.

## Files

`web/src/territory/tile.js`, `web/src/site.js`, `game/fx/colors.gdshaderinc`, `game/fx/particles.gdshaderinc`, `game/weapons/flash.gdshader`, `game/world/lamplight.gdshaderinc`, `game/world/light.gdshaderinc`, `game/world/site.gdshaderinc`, `game/zombies/horde.gd`, `game/menu/start_page.gd`, `game/menu/stage.gd`, `game/people/shop_page.gd`, `game/weapons/inventory.gd`, `game/map/map.gd`, `game/territory/city.gdshaderinc`

Tests: `web/test/territory.test.mjs`, `web/test/rims.test.mjs`.

## Checks

- `bun test`: 93 passed. New tests: the bed of a water, the board of a sheet, two sheets of one slope, and all roofs of the model.
- The Godot tests of the changed modules: 2989 passed. One test of the names of the zombies failed once in this long run. It passed in 3 runs alone, on `main` and on the branch.
- The pictures below are from the web build on two computers: spikes, beams and pause on Linux, all others on a Mac.

## Known limits

- A thin rim of light stays on the fingers at a shot at night.
- The flash of a grenade is cut in a straight line by the ground, as before.
- The title of the map takes 3 lines in a window that is 700 px wide.

## Pictures

Under the bridge of the Daugava:
![The bank under the bridge](img/2026-12-27-artefacts-eyes/spikes.webp)

A shot of the PM at night:
![The flash and the hand](img/2026-12-27-artefacts-eyes/flash.webp)

The dead in the sun:
![Shadows of the dead](img/2026-12-27-artefacts-eyes/shadows.webp)

The ridge of the garages:
![The ridge](img/2026-12-27-artefacts-eyes/ridge.webp)

The border of the map in sleet:
![Trees in the fog](img/2026-12-27-artefacts-eyes/fog.webp)

A beam near a lamp:
![The beam](img/2026-12-27-artefacts-eyes/beams.webp)

The pause menu, 700 px wide:
![The pause menu](img/2026-12-27-artefacts-eyes/pause.webp)

The loadout:
![The loadout](img/2026-12-27-artefacts-eyes/loadout.webp)

The large map, 700 px wide:
![The title of the map](img/2026-12-27-artefacts-eyes/map.webp)

