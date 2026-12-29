# The dead break the doors

Date: 2026-12-29. Part of [#190](https://github.com/edgarMeinart/Kalkune/issues/190).

## What changes for the player

- A shut door stops the dead only for some seconds. A room door stands 4 blows, a flat door 5, a wooden street door 6 and a steel one 7. A brute breaks a wooden door with one ram.
- You see how far they are. The leaf cracks, a hole opens with an arm in it, the leaf hangs from one hinge, and then it falls into the room. A steel leaf gets dents.
- You can shoot through the hole. The dead do not bite through a shut door.
- Hold the use key at a door that they beat, and you hold it. That takes the damage of two blows. A short press opens the door, as before.
- Up to three of them work at a door. One strikes, the others push. More doors of a house are attacked when more players are there.
- A broken door stays open until the house is restored. The lock of a garage or a gate gives way, and it opens.

## How it works

- The server decides when each blow lands and what it does. All players see the same door, and a player who joins later sees the damage.
- The pieces of a leaf use the shader of the doors. There is no new program for the graphics card.
- The dead choose their way by the time that a door costs them.

Windows are a later step.
