# Trees through a sight, and what falls in the streets

Date: 2026-12-27. Pull request: [67](https://github.com/edgarMeinart/Kalkune/pull/67)

## What changes for the player

- Trees between 48 m and 96 m are visible through a magnifying sight. They also stay while the sight goes to the eye and back.
- When a fence, a sign or a post falls, its bullet marks go with it. Chips fly, and brick and concrete make dust.
- A lamp post that falls makes an electric arc with its light.
- The leaves of the doors have the light of their room in all houses.
- After a fault of the network, one good answer of the host starts all waiting files again, also the rooms of the houses.
- When the detailed houses of a tile come late, they take the place of the simple ones in one frame. The ground stays under the player.
- The river mirrors the near houses, bridges and lights of the city, and not only those farther than 900 m.
- The far concrete fence has the relief of its panels.
- The blades of grass stand on the ground. Before, they stood up to 13 cm over it, or 10 cm in it.
- Grass grows on a slope up to 22 m above the eye. Before, the limit was 10 m.
- A bullet marks up to 8 trunks on its way. Before, the limit was 3. The tracks of the nearest 4 vehicles press the grass down.

## Causes

- The near tree and its picture had two different rules for the distance. Through a sight, the picture went at half the distance, and the leaves did not come. At these distances there was no tree.
- The marks and the thing did not know each other.
- The web build keeps the data of an instance as numbers with 11 bits. The town has 8056 rooms, so from room 2048 on a leaf got the light of a different room.
- The engine changes the colour of a picture a little when it writes it. The map of the lawn keeps the height in a colour, so each height was wrong.

## How it works

- `game/plants/field.gdshader`: `arrives` gives the colour that the engine writes as the correct number.
- `game/plants/leaf.gdshaderinc`: `tree_far` and `tree_room`. The leaves, the bark and the picture use them.
- `game/plants/trees.gd`: the list of the near trees has a margin of 3 degrees round the field of the sight, and is new after a turn of 2.8 degrees.
- `game/territory/things.gd`: `_wipe` removes the marks nearer than 0.1 m to the boxes of the thing. The chips and the dust have the numbers of `things.js`.
- `game/territory/town.gdshaderinc`: the number of the room comes in two parts.
- `game/territory/territory.gd`: `_old` keeps the tile until the new one is in the picture and solid.
- `game/territory/city.gd`: nearer than 700 m to the river, a third camera makes the picture for the water. It stands under the water, at the mirror place of the eye, and sees the whole city at half the size.

## Checks

- `test_plants.gd`: the list of the near trees with a sight, without it and after a turn. `test_territory.gd`: the chips, the marks and the arc, the swap of a tile frame by frame, the eye under the river.
- The web build on a Mac (Chrome, Metal), also at pixel ratio 2 with the limits of a Mac. The console has no script error.
- The leaves of 27 doors near (-60, -300): in main, no leaf had the number of a room there. After the repair, all 27 have it.
- The height of the ground in the map of the lawn, at 5 heights of the eye: the picture has the calculated colour.

## Pictures

Left: main. Right: this change.

Trees at 68 m and at 69 m through the PSO-1:

![](img/2026-12-27-gaps-world/trees.webp)

The river by day and at night:

![](img/2026-12-27-gaps-world/river.webp)

A pillar with bullet marks, 3 s after its fall:

![](img/2026-12-27-gaps-world/pillar.webp)

A lamp post in the first moment of its fall:

![](img/2026-12-27-gaps-world/arc.webp)

The grass in main, after this change, and in the three.js game:

![](img/2026-12-27-gaps-world/grass.webp)

## Known limits

- In a detailed house one lamp casts shadows, not three. This is on purpose: each more shadow costs frame time.
