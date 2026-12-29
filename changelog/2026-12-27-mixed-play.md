# Players of the old page and of the new page play together

Date: 2026-12-27. Pull request: [72](https://github.com/edgarMeinart/Kalkune/pull/72). Part of [#42](https://github.com/edgarMeinart/Kalkune/issues/42) and [#37](https://github.com/edgarMeinart/Kalkune/issues/37).

## What changes for the player

- When no server answers, the page does not send the player back to the menu. He plays alone, and a line in the game tells him so in English, Latvian or Russian.
- After "Restore the map", all doors are shut on the new page too. Before, each open door stayed open there, and the garages were open that are shut on the other pages.
- After "Restore the map", the tyre marks are gone, and a player who stood in a crater stands on the ground.
- After "Sign out", the player can type another name at once.
- The server refused about 1 of 100 shots in automatic fire. It does not refuse them any more.

## Why

One page moves the zombies and the vehicles for all players. This run proves that an old page (three.js, `kalkune-16` at `b6270311`) and a new page (this port) can do this together.

`ACCEPTED` stays `false` in this pull request.

## How it was tested

- A private build of the server (`kalkune-16-server` at `b74729a`) ran on this computer. Extra lines in the log show each message that the server refuses, with the line of the code.
- One Chromium had an old page and a new page. Each page had its own relay. The relay counts each frame by its type and can stop or cut the link.
- Keys, clicks and the mouse were real input events. Commands of the page moved the players over long ways and turned their view.
- The script stops at once when a page asks for a socket on another host. Each page asked only for `127.0.0.1`.
- Both pages gave their state as numbers: doors, lamps, panes, holes, craters, trees, things, vehicles, zombies, clock, weather.
- The build differs from the live build in the flag `ACCEPTED`, the address of the server and two commands that give the state.

## Change of the owner

The server gives a zombie to the nearest living player, and a vehicle to its driver. The run had a wave of 30 zombies with 80 times the health.

Distance of the same zombie on both pages, half / 95 % / largest, in m:

| | Old and new page | Two old pages |
| --- | --- | --- |
| Both players stand | 0.08 / 0.36 / 1.47 | 0.08 / 0.27 / 0.86 |
| Players change places, 4 to 28 zombies change the owner | 0.08 / 0.40 / 1.15 | 0.08 / 0.34 / 0.72 |
| Old page moves them at 4 to 5 frames per second | 0.27 / 1.0 / 3.9 | 0.05 / 0.29 / 0.49 (it had 1 zombie only) |
| New page moves them at 4 to 5 frames per second | 0.04 / 1.0 / 2.5 | |
| Siege of 3 waves, 35,047 samples | 0.06 / 0.19 / 0.69 | |
| Ambush | 0.11 / 0.42 / 0.81 | |

What happens at a change of the owner. The step is the way between the last pose of the old owner and the first pose of the new owner.

| The owner | Goes to | Zombies | Until the first pose | Largest step |
| --- | --- | --- | --- | --- |
| Old page, link stands for 6 s | new page | 16 | rule of the server, 3 s | 0.53 m |
| New page, link stands for 6 s | old page | 30 | rule of the server, 3 s | 0.53 m |
| Old page, link cut | new page | 30 | 0.7 s | 1.07 m |
| Old page closed | new page | 18 | 0.6 s | 0.47 m |
| New page closed | old page | 28 | 0.6 s | 0.56 m |
| Old page hidden | new page | 25 | rule of the server, 3.5 s | 0.30 m |
| New page hidden | old page | 30 | rule of the server, 3.5 s | 0.53 m |

Two old pages have a largest step of 0.67 m. No zombie was there twice, none was lost, and none fell through the ground. The largest way down was 0.33 m.

The cut of the link of the new page moved 26 zombies. Its number for the step is not usable, because the script moved the players at the same time. The poses showed no jump.

Distance of the same vehicle on both pages while it moves, half / 95 % / largest, in m:

| Driver | Speed | Distance |
| --- | --- | --- |
| Old page, new page beside him | 17 m/s | 0.54 / 0.95 / 1.10 |
| New page, old page beside him | 17 m/s | 1.19 / 2.03 / 2.15 |
| Two old pages | 13 m/s | 0.60 / 1.34 / 1.39 |
| BTR, old page drives, new page has the guns | up to 6 m/s | 0.32 / 0.56 / 0.61 |
| BTR, new page drives, old page has the guns | up to 6 m/s | 0.58 / 0.69 / 0.74 |

- The link of the driver breaks at speed: the car rolls on with the passenger, in both directions (38 m and 43 m).
- A driver at 5 frames per second gives a car that moves in steps on the other page, in both directions. The rule for gaps over 0.15 s is the same in both pages.
- A parked car that is rammed moves 34 to 37 m and stops at the same place on both pages.
- The gunner fired 8 rounds from the BTR in both directions.

## Play together

The two pages played together in several runs. The longest had both pages for 17 minutes without a reload.

![Left the old page, right the new page: ambush, C4 with the radio, BTR with gunner and driver](img/2026-12-27-mixed-play/together.webp)

Each line was done by both kinds of page, and the numbers were the same on both:

- shots at a player, wounds, death, respawn after 3.1 s
- rockets: holes, craters, broken panes
- C4: laid, disarmed by the other player, exploded by radio
- grenades, damage of the blast
- doors, switches, curtains, electric panels, meters
- 8 trees and a road sign that a car broke
- weather, hour, clock (0 s of game time apart), marks on the map
- shop, talks, the end of a call for help, the end of an ambush (150 for each player)
- siege of 3 waves: wave, kills and end
- spectator: he sees the other player, and the other player does not see him
- a page that comes later gets the world of the other one, in both directions
- "Restore the map" by both: 42 door states, holes, craters, panes, trees and lamps are the same. A player in a crater came up 0.24 m.

## Again on the newest main

`main` moved during this work. A short run with the merge of `308a070` gave the same result. 22 zombies changed the owner twice with a step of at most 0.55 m. The link of the old page was cut, and 28 zombies went on after at most 0.8 s with a step of at most 0.64 m. The 40 door states, 16 vehicles, things, weather and clock were the same.

Other work loaded the computer in this run, and the pages had 10 to 20 frames per second. There, a car with a driver on the new page was up to 5 m behind on the old page.

## Messages to the server

The server log has no message that it could not read, and none over its rate limit. The largest message of the new page had 512 bytes. The server takes up to 1024.

Messages per minute in the siege, with the bytes of one message:

| | Old page | New page |
| --- | --- | --- |
| State of the player | 365, 18 B | 394, 18 B |
| Shot | 117, 73 B | 116, 90 B, after the repair 78 B |
| Hit | 117, 78 B | 115, 81 B |
| Ricochet | 30, 104 B | 24, 135 B, after the repair 108 B |
| Poses of the zombies it moves | 445, 103 B | 245, 181 B |

The server refused the same kinds of messages from both pages. They were poses that were on their way when the owner changed, and the teleports of the script. The one difference was 4 of about 350 shots of the new page, 68 ms after the shot before. After the repair, 89 shots in automatic fire had no such refusal.

## Entry on the live address

A private build with `ACCEPTED := true` took the way of the live page to a server on this computer.

![Sign-in on the old page, first visit of the new page, in the game, full server, old page version, no server](img/2026-12-27-mixed-play/entry.webp)

| Case | What the player sees |
| --- | --- |
| Name and code word on the old page, then the first visit of the new page | "Signed in as Berta" with his name, character, kit and language. Play brings him in without the code word. |
| Guest | He is in with 1,000 money. |
| Wrong code word | "Wrong code word. Try again." |
| Full server | "The server is full: 100 players. You can still spectate." |
| Server with another protocol | "Your version of the game is old. Reload the page (Ctrl+Shift+R)." |
| Server stops in the game | The menu, "No connection to the server. Check your internet and try again." After the start of the server, Play brings him in with his saved sign-in. |
| No server | He plays alone in the yard with the rules for a lone player, with the line "The server does not answer. You play alone. Reload the page (F5) to try again." He can walk and shoot. |

## Causes and repairs

- **Doors after a restore.** The module `net` took `welcome`, `set` and `gates`, but not `rebuild`. No module shut the doors. Two new pages had the same fault, so their comparison was equal.
- **Refused shots.** The page measured the time between two shots with the clock of its frames. After a long frame, two shots went out 68 ms apart. The server takes no shot before 80 ms for a gun with 100 ms. The page now uses the clock of the computer.
- **Long numbers.** The page sent `2.8000000000000003` for `2.8`. A shot had 90 bytes, on the old page 73. It now has 78 bytes on both pages.
- **Name after a sign-out.** The field took no focus until the next answer of the server. `start_page.gd` gives it back at once.
- **No server.** `net.gd` counts 10 s for a server that does not answer, tries one more time, and then lets the player play alone.

## Known limits

- A C4 charge breaks lamps on each page by itself, and the server does not hear of it. One lamp of 1756 was different after two charges. The old game has the same rule.
- A hidden page stops its zombies for 3.5 s. Then the server gives them to another page. This is the same for both pages.
- While somebody drives, the other page shows the vehicle about 0.1 s later: up to 2.2 m at 64 km/h. Two old pages show the same delay.
- Nobody listened to the sounds.

## Files

`game/net/net.gd`, `game/world/site.gd`, `game/destruction/destruction.gd`, `game/vehicles/vehicles.gd`, `game/vehicles/guns.gd`, `game/weapons/weapons.gd`, `game/menu/menu.gd`, `game/menu/start_page.gd`, `game/hud/hud.gd`, `game/menu/lang/menu.json`. Tests: `game/tests/test_net.gd`, `game/tests/test_interface.gd`, `game/tests/test_destruction.gd`.
