# The flamethrower

Date: 2026-12-29. Issue #260.

## What changes for the player

- Each dealer sells a flamethrower for 2400 Ls. It takes one of the two main places. A tank is 8 s of fire, and a new one takes 4.8 s.
- The stream reaches 12 m. It falls a little and goes with the wind. Hold aim to make it narrow. The wide nozzle is free: 8 m far and wider.
- Fuel burns on the ground for 5 s, in the rain for 2.5 s. A sweep makes a strip across a street.
- A zombie in the fire burns on for 4 s and ignites the one beside it. A walker turns away and beats at its coat, a runner goes on straight ahead, a screamer goes back. A burning one can still reach you. Bosses take half of the damage and go on.
- Your own fire hurts you. Hold the key for the use for 1.5 s and stand still to beat out the flames, also on a friend beside you. Water puts them out at once.
- A car is lost after 5 s in the stream, a BTR after 75 s.
- A tree burns after 1.5 s in the stream. The fire climbs into the crown, the leaves fall, and the tree stays black for 5 minutes. A crown right beside it can catch fire too.
- The walls of the wooden houses burn, and the fire goes on along the wall, first upwards. Brick houses do not burn. Fences and wooden doors burn alone. A fire makes no hole, and no house falls.
- Black smoke stands over a burning tree and a burning house. Zombies and turrets do not see through it.
- Rain makes all of it harder to burn, and the fire does not spread.
- At house 16 and at the dealers no player, no car, no tree and no house burns.

![The flamethrower](img/2026-12-29-flamethrower/gun.webp)

## How it works

- The server owns the fuel, the times, the damage and the spread: `jet`, `burn` and `beat` (README of kalkune-16-server).
- `game/fire/fire.gd`: the way of the fuel, the report to the server, and all that burns. The flames are the fire book of `fx`, and the light goes through `lamps`.
- `game/fire/wood.gd`: trees, walls and fences. The page tells the server where a burning square has no wall.
- `tools/wood_houses.py` makes the list of the 1656 wooden houses, of 4813 with details.
- The three shaders of the trees take the char from the number that has the random value of the tree. They stay the same programs.
- `tools/flamer.py` makes the model `game/weapons/flamer.json`. It has the stock, the grip, the texture and the poses of the PKP, so there is no new archive.
- No new shader, no new texture and no new form of vertices.

## Checks

- `game/tests/test_fire.gd`: the material and the vertices are those of the PKP. A tank is 8 s, and a wall stops the stream. The flames of 128 fires fit into the picture.
- The same file: a tree burns, goes black and comes back; a wooden wall burns, brick and a hole do not.
- `game/tests/test_zombies.gd`: a walker, a runner and a leap in the fire.

## Known limits

- Not seen in a browser yet. The frame time and the number of render pipelines are `Not measured`.
- The sounds are those that the game has: the fire of a car, the hiss of a smoke grenade, the empty gun.
- A far tree goes black, but its leaves do not fall in its far picture.
- Without a server (a visitor who plays alone) trees and houses do not burn.
- The setting for less gore of the issue is not there.
