# Room for a fight with a squad: fewer render pipelines

Date: 2026-12-29. Pull request: [230](https://github.com/edgarMeinart/Kalkune/pull/230). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- A fight at a strongpoint with a squad and walls has more room below the limit of 96 render pipelines that Chrome has on a Mac. Above this limit a frame is about 10 ms slower. The picture stays the same.

## Cause

A squad needs 4 render pipelines and the walls need 2. So the count at Jubilejas was 94 at night, without a fight. The limit of our check is 90.

## Repair

- The outer walls of the town, the ground of a tile and the interiors have one shader. The uniform `solid` tells them apart (`game/territory/town.gdshaderinc`).
- The names and the lines of a squad are text of the HUD (`game/folk/squad_tags.gd`), not a `Label3D`. Size, colour and fading are the same. A ray, 10 times in a second, finds out if a wall hides the head.
- A calm person who is out of the view gets 15 poses in a second, as a person far away does. Only his shadow can be in the picture. A person who fights gets a pose in each frame, because his shots begin at his gun (`game/players/actor.gd`).
- `tools/pipelines.mjs` counts with 8 walls and a squad now, and also at Darza.

## Measurement

`tools/pipelines.mjs`: the most pipelines in a view over a turn of 360 degrees, with 8 walls and a squad.

| Place | Before | After |
| --- | --- | --- |
| House 16, breach 1, noon | 91 | 87 |
| House 16, strongpoint, night | 85 | 81 |
| Manor, strongpoint, noon | 80 | 76 |
| Jubilejas, strongpoint, night | 94 | 90 |
| Tower, breach 1, noon | 92 | 88 |
| Darza, strongpoint, night | not counted | 78 |

There is no measurement of the frame time on the Mac yet.

## Known limits

- A name goes away at once behind a wall. Before, the wall hid it letter by letter.
- Leaves, vehicles and the own gun do not hide a name.
- The names of players are a `Label3D` as before.

## Pictures

Left before, right after: a squad by day and at night, a house of the town at night, a hole in a detailed house.

![Before and after](img/2026-12-29-squad-pipelines/views.webp)
