# Acceptance of the play, part 1: entry, dealers, craters, the crew of the BTR, the first-person clips

Date: 2026-12-27. Pull request: [#21](https://github.com/edgarMeinart/Kalkune/pull/21)

## What changes for the player

- A crater in setts, pavers and gravel has the broken edge and the bed of its own ground. Before, each of them was a crater in earth.
- After a wrong code word the next text replaces it. Before, it was added to the wrong one, and the right word was refused too.
- A spectator opens no door and uses no switch. Before, the key F turned a door on his own page only.
- The list at the top left names the zombie, the car or the gun that killed somebody. A grenade and the guns of the BTR have their own pictogram. It also tells who chose the hour or the weather and who restored the map.
- New sounds that the old game had: an own kill, a bullet or a claw on the own body, the choking of a player who drowns, a purchase that the dealer refuses. The body falls half a second after the death, not at the same time.
- A player who cannot get up under something low sees why.

## Faults and causes

| Fault | How to repeat it | Cause |
| --- | --- | --- |
| Craters in earth on setts, pavers, gravel | C4 at -812, -406 (setts), 707, 182 (pavers), 122, 1414 (gravel) | One query of the physics gives at most 512 hits, and Jolt counts each triangle of a mesh as a hit. Two large bodies used up the list; the ground under the blast never went to the worker. Now the query goes on without the bodies that it found, until nothing is left. |
| The next code word is added to the wrong one | Play with a wrong word, then type at once | The page selected the text, and showed itself again directly after that: this takes the selection away. |
| A spectator opens doors | Spectate, look at a door, F | Only `Player.aimed_door()` asked for a spectator; `main.gd` has its own look for the door. Both ask `Player.can_act()` now. |
| Causes and sounds are missing | A death by a zombie; an own kill; a hit; a drowning; a refused purchase | They were not taken over from the event switch of `game.js`. Found by a comparison of all sound calls and of all events with the old code. |

## Files

`game/destruction/destruction.gd`, `game/menu/menu.gd`, `game/main.gd`, `game/player/player.gd`, `game/players/players.gd`, `game/lamps/lamps.gd` (the line of a chosen hour), `game/people/people.gd`, `game/weapons/weapons.gd`, and the tests `test_destruction.gd`, `test_interface.gd`, `test_movement.gd`, `test_players.gd`.

## How it was played

Web build in Chromium without a window, 1280 × 720, a local server of protocol 17 (ef0a6fe). Keys, clicks and the mouse are real input events. Commands of the page put a player at a place, turned his view to a target and chose his kit. The server is a private copy with these changes for the tests: a lower limit of players, another protocol number, more money at the start, and the missing entry `reactions.folk`. Nothing of it is in a repository.

### Entry

| Case | Result |
| --- | --- |
| First visit: the page of the languages, Enter | The door with the name |
| A guest with a name | In the yard of house 16, 100 health, the mouse is caught |
| A new name with a code word | Signed in; after a reload the door says "Signed in as …" and Play enters without a word |
| A wrong code word | "Wrong code word. Try again.", the text is selected; the right word typed at once enters |
| The server does not know the sign-in any more | "expired", the field for the word again |
| The server is full (limit set to 1) | "The server is full: 100 players. You can still spectate." |
| The server has protocol 18 | "Your version of the game is old. Reload the page" |
| The server stops after 17 s and after more than 20 s in the game | The menu with "No connection to the server"; Play works when the server is back |
| Spectator | W 8 m/s, with Shift 20 m/s, up 8 m/s; a second client got no event about him; a vest on the floor stays there; no gun |

### Two players

- Hits with the Makarov at a leg and at the chest: 100, 75, 50, 25. A shot aimed at the head met the chest. The page of the other shows the direction of the shot.
- A sign falls under bullets on both pages. A steel lamp post keeps its marks and stands, as in the old game: its class has no bullet damage.
- C4 on both pages, fired with X. The four craters are the same on both pages.
- BTR: driver and gunner. The KPVT went from 50 to 34 rounds, the PKT from 250 to 227, the same on both pages. A player stands on the roof while it drives and turns: he moves at most 0.17 m on the hull. The driver sees him up to 0.6 m from his place at 2 m/s, because poses show 0.1 s late.
- A dealer: all six guns bought with the mouse (11,300 Ls), each goes into the hand; the counter and the rack have their guns.

### First-person clips

Each action once, see the sheet. The clip `reload` of 10 guns with rounds left (not of the Makarov and the AKS-74U: the dead killed the player at that moment), `reload_empty` of the Makarov, the AK-74M, the SVD, the TT, the AKS-74U and the MP5, and the RPG-7. The attic hatch opens from the ladder with F.

### Sounds

All 244 names of `mix.json` have the volume and the two distances of the old table, and all their files exist. 4 of them are played by neither game (`glass_crunch`, `punch`, `call_radio_loop`, `call_flare_loop`). Nobody listened: these runs have no ears. The buses and the peaks were not measured yet.

### Tests

interface 221, destruction 103, players 110: all pass. The suites lamps, weapons, people and movement passed in one run together with players; in that run two checks of players failed, because the suites before it leave the site in the tree. Alone players passes, before and after the change. New: the next code word, the feed and the sounds of hits and deaths, all bodies of the ground go to the worker. The full suite runs in CI.

## Screenshots

![The first page, a guest, a wrong code word, a full server, an old page, a server that stopped](img/2026-12-27-accept-entry/entry.webp)
![Craters: the old game (rocket), the port before and now (C4, so they are larger); the smoke still hangs over two of them](img/2026-12-27-accept-entry/craters.webp)
![The BTR with its crew and a player on the roof; the dealer and his goods](img/2026-12-27-accept-entry/btr.webp)
![The first-person clips](img/2026-12-27-accept-entry/clips.webp)

## Known limits

- The door of the spectator was seen as a fault in the web build; the repair is proven only by a test so far.
- `reload_empty` of the Desert Eagle, the AS Val, the M16A4, the RPK-74M, the PKP and the M249 was not seen.
- At the hatch of the attic the own gun is bright blue in the dark (house 16, section A, 9.1, 12.2, 4.1): no lamp belongs to that place, so the gun gets the whole light of the sky. The shader of the old game has the same rule (`k16SkyF` in `lights.js`); the two pictures were not compared.
- The world was ready 76 s after the click at a first visit and at a second one (other programs used the computer). This is requirement 80, not part of this page.
- The page still does not join the server of the players (`ACCEPTED` in `net.gd`).
