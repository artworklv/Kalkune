# The flamethrower

Date: 2026-12-29. Issue #260, first part.

## What changes for the player

- Each dealer sells a flamethrower for 2400 Ls. It takes one of the two main places. A tank is 8 s of fire, and a new one takes 4.8 s.
- The stream reaches 12 m. It falls a little and goes with the wind. Hold aim to make it narrow. The wide nozzle is free: 8 m far and wider.
- Fuel burns on the ground for 5 s, in the rain for 2.5 s. A sweep makes a strip across a street.
- A zombie in the fire burns on for 4 s and ignites the one beside it. A walker turns away and beats at its coat, a runner goes on straight ahead, a screamer goes back. A burning one can still reach you. Bosses take half of the damage and go on.
- Your own fire hurts you. Hold the key for the use for 1.5 s and stand still to beat out the flames, also on a friend beside you. Water puts them out at once.
- A car is lost after 5 s in the stream, a BTR after 75 s.
- At house 16 and at the dealers no player and no car burns.

![The flamethrower](img/2026-12-29-flamethrower/gun.webp)

## How it works

- The server owns the fuel, the times, the damage and the spread: `jet`, `burn` and `beat` (README of kalkune-16-server).
- `game/fire/fire.gd`: the way of the fuel, the report to the server, and all that burns. The flames are the fire book of `fx`, and the light goes through `lamps`.
- `tools/flamer.py` makes the model `game/weapons/flamer.json`. It has the stock, the grip, the texture and the poses of the PKP, so there is no new archive.
- No new shader, no new texture and no new form of vertices.

## Checks

- `game/tests/test_fire.gd`: the material and the vertices are those of the PKP. A tank is 8 s, and a wall stops the stream. The flames of 128 fires fit into the picture.
- `game/tests/test_zombies.gd`: a walker, a runner and a leap in the fire.

## Known limits

- Not seen in a browser yet. The frame time and the number of render pipelines are `Not measured`.
- The sounds are those that the game has: the fire of a car, the hiss of a smoke grenade, the empty gun.
- Trees and wooden houses do not burn yet.
