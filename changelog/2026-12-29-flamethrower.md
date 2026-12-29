# The flamethrower

Date: 2026-12-29. Issue #260.

## What changes for the player

- Each dealer sells a flamethrower for 2400 Ls. It takes one of the two main places. A tank is 8 s of fire, and a new one takes 4.8 s.
- The stream reaches 12 m. It falls a little and goes with the wind. Hold aim to make it narrow. The wide nozzle is free: 8 m far and wider.
- Fuel burns on the ground for 5 s, in the rain for 2.5 s. A sweep makes a strip across a street.
- A zombie in the fire burns on for 4 s and ignites the one beside it. A walker turns away and beats at its coat, a runner goes on straight ahead, a screamer goes back. A burning one can still reach you. Bosses take half of the damage and go on.
- Your own fire hurts you. Hold the key for the use for 1.5 s and stand still to beat out the flames, also on a friend beside you. Water puts them out at once.
- A car is lost after 5 s in the stream, a BTR after 75 s.
- A tree burns after 1.5 s in the stream. The fire climbs into the crown, then the leaves go black from below and fall, and the tree stays black for 5 minutes. A crown right beside it can catch fire too.
- The walls of the wooden houses burn, and the fire goes on along the wall, first upwards. Brick houses do not burn. Fences and wooden doors burn alone. A fire makes no hole, and no house falls.
- Black smoke stands over a burning tree and a burning house. Zombies and turrets do not see through it.
- The stream roars and hisses, and a valve is heard before it. Something near that catches fire makes a short rush.
- A fat zombie that burns bursts into flames.
- Settings, page Screen: "Reduced gore". No blood sprays, no part comes off, and no wound shows. A hit makes dust, and each body stays whole and falls. The fire stays. The rules of the game are the same.
- Rain makes all of it harder to burn, and the fire does not spread.
- At house 16 and at the dealers no player, no car, no tree and no house burns.

![The flamethrower](img/2026-12-29-flamethrower/gun.webp)

The owner played with the first flames and asked for a more real fire. Now the stream is burning fuel: a thin white line at the nozzle, then a thick rope of fire that rolls, falls and goes black. The fire on the ground is low and uneven. The flames on a body stay behind when it moves.

![The stream from the side, by day](img/2026-12-29-flamethrower/side.webp)
![A burning zombie and burning ground at night](img/2026-12-29-flamethrower/night.webp)
![A wooden house burns](img/2026-12-29-flamethrower/house.webp)
![A fat zombie bursts into flames](img/2026-12-29-flamethrower/burst.webp)

## How it works

- The server owns the fuel, the times, the damage and the spread: `jet`, `burn` and `beat` (README of kalkune-16-server).
- `game/fire/fire.gd`: the way of the fuel, the report to the server, and all that burns. The light goes through `lamps`.
- `game/fire/wood.gd`: trees, walls and fences. The page tells the server where a burning square has no wall.
- `tools/wood_houses.py` makes the list of the 1656 wooden houses, of 4813 with details.
- The three shaders of the trees take the char from the number that has the random value of the tree. They stay the same programs.
- `tools/flamer.py` makes the model `game/weapons/flamer.json`. It has the stock, the grip, the texture and the poses of the PKP, so there is no new archive.
- `tools/flames.py` makes the pictures of the flames, `game/fx/flames.webp` (1.3 MB): three gas simulations in Blender, 64 frames. They have the light of the fire, the light on the smoke and the smoke itself, so the fire covers what is behind it.
- `game/fx/fx.gd` draws them with the shader of the fireballs. There is no new shader and no new form of vertices.

## Checks

- `game/tests/test_fire.gd`: the material and the vertices are those of the PKP. A tank is 8 s, and a wall stops the stream. The flames of 128 fires fit into the picture.
- The same file: a tree burns, goes black and comes back. A wooden wall burns, brick and a hole do not.
- `game/tests/test_zombies.gd`: a walker, a runner and a leap in the fire.

## Known limits

- Seen in the web build on an RTX 4060 with still pictures, by day and at night. The largest view of an assault has 89 render pipelines, of 96. The frame time of the new flames and their look on a Mac are `Not measured`.
- The sounds are those that the game has, with another speed: a rocket that flies, a smoke grenade, a burning car.
- "Reduced gore" does not change the bodies that lost a part before the player turned it on.
- A far tree goes black, but its leaves do not fall in its far picture.
- Without a server (a visitor who plays alone) trees and houses do not burn.
