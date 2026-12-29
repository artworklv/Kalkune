# The dead break the doors

Date: 2026-12-29. Part of [#190](https://github.com/edgarMeinart/Kalkune/issues/190).

## What changes for the player

- A shut door stops the dead only for some seconds. A room door stands 4 blows, a flat door 5, a wooden street door 6 and a steel one 7. A brute breaks a wooden door with one ram.
- You see how far they are. The leaf cracks, a hole opens with an arm in it, the leaf hangs from one hinge, and then it falls into the room. A steel leaf gets dents.
- You can shoot through the hole. The dead do not bite through a shut door.
- Hold the use key at a door that they beat, and you hold it. That takes the damage of two blows. A short press opens the door, as before.
- Up to three of them work at a door. One strikes, the others push. More doors of a house are attacked when more players are there.
- A broken door stays open until the house is restored. The lock of a garage or a gate gives way, and it opens.

![A flat door on the fifth floor breaks](img/2026-12-29-door-breach/fifth-floor.webp)

![A room door: cracks, the hole with the dead behind it, the leaf on the floor](img/2026-12-29-door-breach/room-door.webp)


## The upper floors

The dead now find the way to the upper floors. Before, the search for a way ended before it came down to the street, and they stood under you.

## How it works

- The server decides when each blow lands and what it does. All players see the same door, and a player who joins later sees the damage.
- The pieces of a leaf use the shader of the doors. There is no new program for the graphics card.
- The dead choose their way by the time that a door costs them.

## Checks

- 12 flats of house 16 with 3 zombies each, 120 s without a picture: 35 of 36 came to the player. Before, it was 21.
- In the web build with a private server, the dead came from the street through the street door and the flat door. They also came to the fifth floor. The use key held a door for two blows. A second page that came later had the same doors, and the blows went on after the first page left.
- A frame needs about 1 ms more while a door breaks (6.5 ms, before 5.5 ms, on a busy Linux computer).

Windows are a later step.
