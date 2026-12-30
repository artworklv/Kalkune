# No late frames when new parts of the town come

Date: 2026-12-30.

## The fault

On a move over the town the picture stopped for a moment, about four times in a second. The cause was not the loading of the houses. Clocks between the parts of the game showed that the plants used the time in 193 of 195 late frames:

- The reeds. After each 6 m the script looked at each clump of reeds of all loaded tiles, three times.
- The trees. After each new tile, each crater and each felled tree, the script asked for each tree of the town if it stands in a crater.

## What changes

- The reeds lie in squares of 16 m, and their numbers are ready (`game/plants/reeds.gd`). A move only puts the squares together. The reeds of a new tile come in parts of 0.5 ms.
- A new tile asks only for its own trees, a crater only for the trees round it, and a felled tree only for itself (`game/plants/trees.gd`). When the ground is whole again, all trees are asked, in parts of 0.5 ms.

The picture stays the same.

## Checks

A flight of 700 m at 25 m/s over new tiles, on a Mac (M1 Pro, Metal, 2790 x 2064, 60 Hz), three visits of each version in turn:

| | Before | Now |
| --- | --- | --- |
| Frames later than 25 ms | 5.1, 4.9, 5.6 % | 0.0, 0.0, 0.1 % |
| 95 % of the frames are faster than | 25 to 26 ms | 18 ms |
| Longest frame | 44, 51, 39 ms | 24, 24, 27 ms |

- Pictures at the lake, above and below the water, by day and by night: no difference that we can see.
- New tests in `test_plants.gd`. Each clump of reeds is there once with its place and picture. The reeds of a new tile come in parts. A crater takes only the tree that stands in it, and the new ground brings it back.
- Not measured: a battle with many craters, and the page with a server.
