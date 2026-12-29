# What a free sector gives

Date: 2026-12-29. Pull request: not open yet. Issue: [#112](https://github.com/edgarMeinart/Kalkune/issues/112), the page part. The page needs a server with the gifts (`feat/sector-use`). On an older server nothing changes, except one thing on the map: icons stand beside the sign of a sector.

## What changes for the player

- **Dealers at the front.** Five sectors have an arms dealer while they are free, with the same goods as in the yard. The map shows only the dealers who are there. Before an attack he says "I pack my things" and leaves.
- **A crate at each strongpoint.** A full crate is shut and has a white cross. The use key opens it and gives health and a vest. Then its lid stays open, and a hint counts the time until it is full again. During an attack it is locked and has no cross.
- **The yard or the front.** After a death, two cards show where you can come back: a house, or the shield at the front line. Press the key for left or right, and the camera flies there. The use key changes between them. The page keeps your choice for the next death. A new player starts in the yard.
- **Cars.** Some free sectors have a car or a BTR. The map shows it.
- **An earlier warning.** The neighbours of a free water tower know of an attack 30 s earlier, and the HUD says why.
- **The map.** The card of a sector lists what it gives, or what it would give when it is free. A dealer or a vehicle at a strongpoint stands beside the sign, not on it.

All texts are in English, Latvian and Russian.

![The two places after a death, the front is chosen](img/2026-12-29-sector-gifts/choice-front.webp)

![The same after the key for left: the yard](img/2026-12-29-sector-gifts/choice-yard.webp)

![The dealer at the railway sidings by day](img/2026-12-29-sector-gifts/dealer-day.webp)

![The same dealer at night](img/2026-12-29-sector-gifts/dealer-night.webp)

![The crate of a strongpoint, full and empty](img/2026-12-29-sector-gifts/crate.webp)

![The car at the brick works, and the warning of the lookout](img/2026-12-29-sector-gifts/car-warning.webp)

![The card of the water tower on the map](img/2026-12-29-sector-gifts/map.webp)

## How it works

- `game/sectors/supplies.gd` draws the crates. A crate is one draw call, with the material and the vertex form of the walls.
- `game/people/shops.gd` has the dealers of the server (`welcome.dealers`, `dealer`). A tent comes or goes while nobody of the page looks at it, or after 15 s.
- `game/players/come_back.gd` keeps the choice and sends `respawn`. `game/hud/back_cards.gd` draws the two cards. `death_flight.gd` turns the camera to the new place without a jump.
- The choice ends 3.8 s after the death, when the camera goes down.
- The page shows all of this only when `welcome` has `dealers`, and the cards only when `next` has `choice`.

## Checks

- Real keys on a private server (62d9d7f), no script error. The player bought a grenade from the dealer at the front for 250 Ls, took the crate and drove the car of the brick works.
- In the same run he died four times. He came back at the front, then in the yard with the key. The third time he came back in the yard without a key, and the fourth time at the front with the key.
- The same page on the server of M1 (2442a78): no dealer, no crate and no cards. No script error.
- Render pipelines at the railway sidings: 67 with the crate and 67 without it. The tent of a dealer adds 6, as in the yard: 64 and 58.

## Known limits

- The server does not tell when a crate comes back. A player who joins later sees an empty crate without a time.
- The tent and the crate at the sidings were seen. The other four dealers, the BTR of Lielā iela and the cars of three sectors were not looked at in the game.
- At night a crate has no light of its own.
