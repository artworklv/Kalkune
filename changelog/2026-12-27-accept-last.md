# Acceptance, the last part: the memory of a long evening, the first hole, the rows that were open

Date: 2026-12-27. Pull requests: [#32](https://github.com/edgarMeinart/Kalkune/pull/32), [#33](https://github.com/edgarMeinart/Kalkune/pull/33)

## What changes for the player

- The page does not grow any more while you play: three leaks are closed.
- The first rocket at a house of the territory takes no houses away. Before, the walls of all houses of the territory were gone until the graphics card had new programs: less than 1 s to more than 6 s, then black.
- The dead do not beat on a door that is not there any more, in a street that you left and entered again.

## Memory: a cache or a leak?

Both. One page, 18 minutes, a sample each minute after a forced cleaning of the JS heap; 1280 × 720, Chromium without a window and without a limit of the frame rate, so the leaks that count frames are faster here than at 60 frames.

### Before (build of 13:19, without the small textures of pull request 26)

| After | Page, rss MB | Graphics process | WebAssembly heap | JS heap | Objects | Nodes | Video |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Start | 1796 | 2309 | 1098 | 73 | 122,643 | 41,874 | 1698 |
| 5 minutes at one place | 1695 | 2303 | 1098 | 88 | 122,720 | 41,893 | 1700 |
| 3 km of tiles, round 1 | 2038 | 2331 | 1199 | 123 | 127,357 | 42,793 | 1703 |
| Round 2 | 2056 | 2320 | 1300 | 123 | 128,097 | 42,801 | 1705 |
| Round 3 | 2106 | 2330 | 1300 | 141 | 128,777 | 42,800 | 1705 |
| 200 shots, 10 rockets, charges, round 1 | 2251 | 2490 | 1300 | 152 | 135,870 | 44,705 | 1766 |
| Round 2 | 2281 | 2498 | 1300 | 187 | 137,003 | 44,814 | 1769 |
| Round 3 | 2292 | 2504 | 1300 | 189 | 136,544 | 45,017 | 1771 |

"Restore the map" did nothing in this run: the server takes it only from the account of the owner. A second run with that account restored the map after each round: 10 holes and 10 craters became 0 and 0. The objects before the restore were 130,395, 130,870 and 130,566, after it 127,889, 128,357 and 128,387.

What has a limit: the WebAssembly heap never gets smaller, so it stands at the most that was ever needed at once (tiles on their way in); the video memory; the sounds that were played once. What had none:

| Leak | Size | Cause | Repair |
| --- | --- | --- | --- |
| JS heap | 14 MB of tables became 124 MB in 11 minutes | The engine numbers its WebGL objects with one counter that never goes back, and it fills the table of each kind with null up to the new number. Each frame makes new fences, so all tables grew for ever. | The numbers of deleted objects are given again: `web/src/glNames.js`; `tools/engine.mjs` puts it into the exported `index.js` and stops the build when the text of the engine is another one. |
| Bodies of the tiles | 10,800 objects for each 3 km; without a window 8,196 objects and 10 MB of the engine for each round | The way finder of the zombies notes each body that comes. Only its scan took out those that went, and the scan runs only while zombies are there. | A body leaves the list at the moment when it leaves the world (`way_finder.gd`). |
| Doors of the tiles | about 29 leaves for each round, and the same in the worker | A tile that comes again makes new doors. The old ones stayed, shut for ever, at the same place, and the dead beat on them. | The door leaves the way finder and its worker with its tile. |

### After

The same way over the tiles, with all repairs (with pull request 26 and 27, so with smaller textures):

| After | Page, rss MB | Graphics process | WebAssembly heap | JS heap | Objects | Nodes | Video |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Start | 1880 | 2002 | 1056 | 69 | 122,733 | 41,915 | 1301 |
| 3 km of tiles, round 1 | 1730 | 2024 | 1056 | 70 | 126,365 | 42,813 | 1319 |
| Round 2 | 1761 | 2029 | 1160 | 69 | 126,387 | 42,813 | 1319 |
| Round 3 | 1955 | 2035 | 1160 | 69 | 126,711 | 42,815 | 1323 |
| Round 4 | 1836 | 2024 | 1160 | 69 | 126,751 | 42,825 | 1324 |

With the repair of the tables only, before that of the bodies, the rounds 2 to 5 had 135,741, 146,556, 157,317 and 168,085 objects.

Without a window (all 20 modules, three rounds of the same three places): 122,768, 122,773 and 122,773 objects, 1803.4, 1803.5 and 1803.5 MB of memory of the engine. Before the repair: 130,654, 138,850 and 147,061 objects, 1812, 1825 and 1835 MB.

A siege of 17 minutes after the repair of the tables: the page 1.80 to 1.89 GB, the JS heap 65 to 67 MB, its tables 9.6 MB at the start and at the end, 40,521 nodes became 40,748.

## The first hole

A hole changes the shaders of all houses of the territory. A draw call whose program is not ready is left out, so all walls were gone, and then black while the program of the light was missing. Now the page makes the new programs beside the game and changes the materials after that; the hole shows about 3 s after the first rocket of a visit, later holes at once. A blast at a house without rooms or in a field changes nothing.

How long it lasts depends on the graphics driver. In the first run all walls were still gone 6 s after the rocket and black 3 s later. With a warm cache of the driver it was not to be seen again; with the cache switched off, main shows it 0.35 s after the rocket and not any more after 1.2 s.

![Before the rocket, 0.35 s and 6.5 s after it: main above, this branch below](img/2026-12-27-accept-last/first-hole.webp)

## One broken pane that differs

The page of the shooter breaks a pane at once, as the old game does (`game.js`: `glass.breakPane` in the flight of the bullet), and tells the server where the bullet ended. The server counts a shot only when 0.8 of the time between two shots went by. Two messages that come a little too close together are refused, together with their panes. A private server that writes its reasons showed it: 1 of 622 shots with the AK-74M came 77.5 ms after the last one (the limit is 80 ms). With the MP5 one refused shot had pane 6: broken on the page, whole for the server, all other 13 panes the same. The old game has the same rule on both sides, so nothing was changed. The pane mends with "Restore the map".

## Rows

| Row | What was played | Result |
| --- | --- | --- |
| 51 | A rocket from 9 m and a charge on the wall: a placeholder house (268, 297), the concrete fence of the border (-1465, 1680), the rails of a level crossing (299, -526) | No hole. The ground gets its crater, the rails and sleepers stay. |
| 79 | Desert Eagle, AS Val, M16A4, RPK-74M, PKP, M249 shot empty with the real trigger | `reload_empty` plays by itself: 1.9, 2.7, 2.2, 2.9, 6.0, 5.8 s, then the magazine is full. The test server gave him the guns. |
| 93 | A stand-in for the interface of the language model on this computer | An event, its step and a talk with three answers show the made-up texts in English, Latvian and Russian; the language was chosen with the mouse. No real model was asked. |
| 97, 100 | Journey `evac`, two runs to the end | Two grannies, then three singers from two places: F beside them, they walk to the car, ride (seats taken on the plan of the car) and stand in the yard at the end; 500 Ls |
| 9 | Spectator at door 73, key F by `tools/page.mjs` | The door stays, no hint |
| | `key('Enter')` of `tools/page.mjs` | It chooses English on the first page |

## Siege

One run from wave 1 to wave 10 without a stop, 10 minutes and 18 seconds, started with the button of the pause page. **The zombies had 0.04 of their health and the bosses 0.06**, the breaks were short, the player had the M249 and 62 lives, and commands of the page brought him to the dead instead of waiting for them. So this proves the course of the siege, not how hard it is.

| Wave | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Zombies | 13 | 18 | 23 | 28 | 37 | 44 | 47 | 56 | 66 | 72 |
| Seconds | 10 | 23 | 48 | 45 | 61 | 44 | 59 | 74 | 95 | 98 |

Bosses: the Brute in waves 3 and 10, the Siren in 6 and 10, the Glutton in 9. The player died three times (62 lives became 59). The end: "You held out", 404 killed, 48 heads, +1500 Ls (1050 Ls at the start, 15,525 at the end), a crate with F, the line of Lyokha on the radio, the newspaper. The page had 1.64 GB before and 2.09 GB after it, the JS heap 67 and 67 MB. A run of 18 minutes with all repairs, in which the script did not find the last three of wave 5, stood at 2.0 to 2.1 GB for its last 14 minutes.

![Waves 1, 7, 8, 9, 10, the Brute, the end](img/2026-12-27-accept-last/siege.webp)


![A charge at the fence and the rails, the journey](img/2026-12-27-accept-last/rows.webp)
![The empty magazines](img/2026-12-27-accept-last/reload.webp)
![The texts of the stand-in, the door of the spectator](img/2026-12-27-accept-last/texts.webp)

## How it was played

Web build in Chromium without a window, a private local server of protocol 17 (ef0a6fe). Keys, clicks and the mouse are real input events; commands of the page bring the player and his car over long ways and turn his view. Changes of the private server, none of them in a repository: the missing entry `reactions.folk`, weaker zombies, all guns owned, the reasons of refused shots, the address of the stand-in.

One more fault that the engine with checks showed: `folk.usable` had the name that `main.gd` asks of each module, with other parameters. A build with checks stopped there in each frame. It is `use_at` now.

Tests: territory, zombies, folk, people 275 passed; `glNames` and `ways` 6 passed. New: the names of the WebGL objects, the door of a tile that comes again, the bodies of a tile without a zombie. The full suite runs in CI.

## Files

`game/zombies/way_finder.gd`, `game/territory/{materials,houses,territory}.gd`, `game/core/shaders.gd`, `game/folk/folk.gd`, `game/people/people.gd`, `web/src/ways/index.js`, `web/src/glNames.js`, `tools/engine.mjs`, `tools/build.sh`, and the tests.

## Limits

- The evening of a player was not played: the longest run after the repairs is 18 minutes.
- Row 97 and 100: that somebody sits in the car is seen on the plan of the car and by the state; the survivors are hard to see behind the glass.
- The real language model was not asked.
