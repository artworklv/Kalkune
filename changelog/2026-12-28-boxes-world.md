# Houses, streets and glass: the small differences that were left

Date: 2026-12-28. Pull request: [80](https://github.com/edgarMeinart/Kalkune/pull/80). Part of [#45](https://github.com/edgarMeinart/Kalkune/issues/45), [#46](https://github.com/edgarMeinart/Kalkune/issues/46), [#47](https://github.com/edgarMeinart/Kalkune/issues/47), [#53](https://github.com/edgarMeinart/Kalkune/issues/53).

## What changes for the player

- Far houses have the colours of their walls and roofs. Before, all of them were pale sand until their tile came: for about 1 s after a long jump, and always beyond 480 m.
- When the detail of a tile comes late, the lawn, the trees, the street lamps and the doors stay in the picture. Before, the lawn was bare for 0.2 s.
- A hole takes the furniture that stands in it, also in the page. A crater takes the trees that stand in it.
- A hole takes a lamp, a switch or a panel at any distance, not only within 30 m.
- A rocket that breaks the wall of a detailed house throws large pieces of the wall.
- The thrown soil of a crater stays off the sides of curbs and porches.
- Corners, the feet of posts and the undersides of stairs are darker, nearer to the three.js game.
- Without the option for shadows, the sun does not light the rooms through the walls any more. People and zombies then have no shadow.
- The first change of this option does not give a black frame any more, because no material needs another program for it.
- In a stair hall, a lit lamp in a flat of the next storey can cast shadows.
- A wire pole without a lamp falls without an electric arc and without the sound of glass.
- The use key reaches through the wire fence of the water tower.
- Light shafts do not lie on the own hands, and puddles do not mirror them.

## Causes

- **Furniture and trees.** `plants` starts before `destruction`, and it asked for that module in its own `setup`. So it heard of no hole and no crater. The tests had another order. It now listens after the signal `built` of the world.
- **The fence.** The repair of #68 was in `Player.aimed_door`, but the use key asks `main.gd`. Both now call `World.touch`.
- **Far houses.** `town_far.glb` has one material for all walls. `tools/far_colors.mjs` reads the tiles and writes the mean colour of the walls and of the roof of 7528 houses (`web/src/territory/farColors.json`, 60 KB). `paint` in `far.js` gives them to the vertices.
- **Late detail.** The old tile stayed in the picture, but its trees, lawn and lamps went away while the new houses were made over several frames. The new houses are now made first (`TownHouses.prepare`). Then all changes in one frame. If only the water was missing, the houses keep their rooms.
- **Pieces of a wall.** `destruction.blast` threw them only for the houses that it knows, and not for those of `territory`.
- **Corners.** The radius and the strength of the engine are not those of the old method. 12 pairs of numbers were compared with the old game at 4 places. The best pair without an outline round the things is 2.5 and 3.5.
- **Shadows.** The option switched the whole shadow map off. The map now stays for 40 m round the eye.

## Checks

- Godot tests of the modules `movement` (59), `territory` (69), `plants` (126), `environment` (171), `lamps` (185), `destruction` (104): all passed. New: the furniture with the real order of the modules, a hole far from the eye, the lamps of a stair hall, a pole without a lamp, the hand and the fence, the swap of a tile with and without its houses.
- `territory.test.mjs`: the colours of a far house.
- The web build in Chromium (1280 × 720, RTX 4060), before and after at the same places. The console has no script error.

| Measured | Before | After |
| --- | --- | --- |
| Frames with a bare lawn when the detail comes late | 15 | 0 |
| Darkest 5 % of the flat, part of the light that is left (old game: 0.79) | 0.95 | 0.91 |
| Darkest 5 % of the stairs (old game: 0.68) | 0.96 | 0.86 |
| Frame in the yard with these corners, median | 9.2 ms | 9.2 ms |
| Frame in the yard without the option for shadows, median | 8.7 ms | 10.0 ms |

## Not a fault

The report "a puddle on a concrete slab ends in a straight line" is about a pavement of concrete. It is dry, it looks the same in clear weather, and the three.js game shows the same picture.

![The slab in clear weather: the three.js game and this game](img/2026-12-28-boxes-world/slab.webp)

## Known limits

- The corners are still lighter than in the three.js game. A higher strength draws dark outlines.
- Smoke is not visible in puddles (the option `ssr`): the engine gives the picture without transparent things.
- The light shafts and the puddles were not seen to differ at the 2 places that were compared. The rule comes from the depth that the hands have.
- No door is within reach behind the fence of the water tower, so the fence was tested only in Godot.

## Pictures

Left before, right after.

The first moment after a jump:

![](img/2026-12-28-boxes-world/far.webp)

A late detail file, 4 frames. Top before, bottom after:

![](img/2026-12-28-boxes-world/swap.webp)

A chair in a hole:

![](img/2026-12-28-boxes-world/chair.webp)

The wall of a detailed house, 6 s after a rocket:

![](img/2026-12-28-boxes-world/pieces.webp)

Corners: the three.js game, before, after:

![](img/2026-12-28-boxes-world/corners.webp)

The option for shadows is off:

![](img/2026-12-28-boxes-world/sun.webp)
