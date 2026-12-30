# No stop of the picture when a text or a squad comes

Date: 2026-12-30.

## The fault

In an assault the picture stopped for 60 to 140 ms about 10 times in 3 minutes, often at a death and after it. A probe beside each of these frames found three causes:

- **Letters.** The engine draws the letters of a font into sheets. For each new letter it sent the whole sheet to the graphics card again, 2 MB and up to 5 times in a frame. In a fight such a package waits for room.
- **A squad.** The script measures where the stock of a gun ends, so that it lies in the shoulder. It read all vertices of the gun back from the graphics card, and waited 60 to 95 ms for them.
- **The ways of the zombies.** For each box that came near, the script made a new mesh and read its triangles back from the graphics card. The wait was 65 to 73 ms.

## What changes

- Only the rows of a sheet that changed go to the card (`web/src/letters.js`). This covers each text, each size and the names of the players. It needs no time while loading.
- The vertices of a gun come from its file, which is in the memory (`GunModels.points`). Only the parts at the end of the gun are looked at (`game/players/actor.gd`).
- The way finder asks for the triangles of one box and one cylinder, and makes them larger for all others (`game/zombies/way_finder.gd`).

## Checks

A real assault on a private server, 200 s by day with one player, on a Mac (M1 Pro, Metal, 2790 x 2064). Two visits of each version in turn, with the letters and the guns repaired, but not yet the way finder:

| | Before | Now |
| --- | --- | --- |
| Frames over 60 ms | 10 and 11 | 4 and 5 |
| Longest frame | 134 and 140 ms | 101 and 98 ms |
| All of them together | 932 and 971 ms | 302 and 405 ms |

With the way finder repaired there is **one** visit only: 1 frame over 60 ms (102 ms). The two visits before it had 3 and 5. The second pair of visits did not take place, so this last step has a proven cause, but no proven number.

- The frame that is left waits for two new programs of the graphics card, at the first burrow. In other visits also the first hit had such a wait.
- `web/test/letters.test.mjs`: the card has the same picture as the engine after new letters, after a letter that goes, and after a larger sheet.
- `test_players.gd`: for each long gun the end of the stock is the same as from all its vertices.
- Letters in a real browser, on Linux with NVIDIA and on a Mac with Metal: each sheet was read back from the card. It was compared with the picture of the engine, in Russian and Latvian. The HUD, the map, the menu and three window sizes were part of it. Up to 80 sheets and 21 million texels, 0 wrong.
- The copies of the sheets take up to 42 MB of memory.
- `test_zombies.gd`: the triangles of a box and of a cylinder are the same as those of a mesh of that size.
