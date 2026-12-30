# The shadow meshes of the houses share their corners

Date: 2026-12-30.

## The fault

Each section of a house has one mesh for its shadows. It had a corner once for each normal and once for each seam of a texture, like the meshes that the player sees. But a shadow has no colour. So 3.1 million corners were in the memory of the graphics card, and the card moved each of them for each shadow map.

## What changes

- A corner of a shadow mesh is there once. It keeps its place, its code for holes and doors, and the information that a hole cuts it as a wall or as a floor.
- A triangle that goes from a wall to a floor keeps its own normals, so a hole cuts it at the same line as before.

## Checks

- Of 1,831,933 triangles, each has the same places, the same codes and the same kind of cut as before. We compared the data of both versions.
- Corners: 3,145,841 before, 1,845,516 now. That is 42 MB less.
- Pictures of both versions show the same shadows by day, with a low sun and with lamps by night.
- They are also the same with open doors and with three holes in the wall of house 16, from outside and from inside.
- The worker of the page needs about 0.1 to 0.3 s more to build the site.
- The time of the loading did not change. It was 36.5 to 37.6 s with the new version and 36.2 to 37.9 s with the old one. Both builds were without the file of ready programs.
