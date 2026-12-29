# An evening of two players on two computers: 71 minutes without a reload

Date: 2026-12-28. Pull request: [#88](https://github.com/edgarMeinart/Kalkune/pull/88)

## What changes for the player

- The page does not grow any more while you play. Before, it took about 70 MB more for each hour, also when you stood still.
- The left sleeve keeps its shape after a reload of the PKP and the M249, and after a quick change of the gun.

## Result

Two players played for 71 minutes without a reload. Page A ran in Chromium on Linux, page B in Chrome on a Mac. Both pages stayed in the game with their first link. No script failed.

The run found one slow leak and one fault of the picture. Both are repaired here. **The hour itself ran on the build before the repairs.** Shorter runs proved the repairs.

## How it was played

- Build: `main` at 2f13435. Private server: `kalkune-16-server` at b74729a on the Linux computer.
- Page A: debug build, 1280 × 720. It reports the faults of scripts and the memory of the engine. Page B: release build, 1728 × 1000 with 2 pixels for each point.
- Both pages had the normal limit of 60 frames per second.
- Keys, clicks and the mouse were real input events. Commands of the page brought the players over long ways and turned their view.
- The server had more money, no random ambushes and short pauses between the waves. The health of the players and of the dead was that of the live game.

The run had 6 equal rounds. A round took 11.2 to 13.6 minutes, not the planned 10. Each round had:

1. A walk, shots at windows, and each player kills the other one.
2. A drive of 2.9 km together in rain. A drives, and the tab of B is hidden for 2 minutes.
3. The way back at night with the lights on. B drives.
4. A siege of 3 waves at night in fog.
5. Rockets, grenades and C4 by A. The loadout, the arms dealer and a talk by B.
6. A step of a quest. After rounds 2, 4 and 6, "Restore the map".
7. Both players at the same place at noon, for the comparison.

![Both pages every 5 minutes](img/2026-12-28-long-evening/minutes.webp)

The rings in the windshield are bullet holes. The script clicked to take the mouse, and the passenger fired one round.

## Every 5 minutes

Memory in MB. "Frame" is the median / 95 % / longest frame of that minute in ms.

Page A on Linux:

| Minute | Part | Page, graphics process | WebAssembly | JS | Objects | Nodes | Video | Frame |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | start | 1906, 1956 | 972 | 66 | 118,214 | 40,536 | 1309 | loading |
| 5 | drive back | 2938, 2061 | 1379 | 67 | 137,429 | 45,142 | 1422 | 17 / 17 / 50 |
| 10 | siege | 2853, 2012 | 1379 | 69 | 141,114 | 46,581 | 1414 | 17 / 50 / 83 |
| 15 | drive out | 3043, 1986 | 1482 | 68 | 118,983 | 39,860 | 1391 | 17 / 17 / 83 |
| 20 | siege | 3248, 2138 | 1482 | 69 | 116,385 | 35,677 | 1413 | 17 / 17 / 100 |
| 25 | same place | 2674, 2134 | 1482 | 69 | 141,634 | 47,091 | 1429 | 17 / 17 / 100 |
| 30 | drive back | 3090, 2053 | 1482 | 69 | 118,280 | 39,619 | 1372 | 17 / 17 / 50 |
| 35 | siege | 2603, 1995 | 1482 | 69 | 136,454 | 44,973 | 1384 | 17 / 50 / 1583 |
| 40 | drive out | 2890, 2032 | 1482 | 69 | 124,578 | 41,638 | 1387 | 17 / 17 / 50 |
| 45 | siege | 2895, 2118 | 1482 | 69 | 143,973 | 47,520 | 1432 | 17 / 17 / 83 |
| 50 | drive out | 3041, 2160 | 1482 | 69 | 146,873 | 48,105 | 1477 | 17 / 17 / 33 |
| 55 | drive back | 3036, 2099 | 1482 | 69 | 139,755 | 46,173 | 1426 | 17 / 17 / 50 |
| 60 | walk | 2725, 2109 | 1482 | 70 | 145,630 | 47,679 | 1440 | 17 / 17 / 50 |
| 65 | drive back | 3264, 2204 | 1482 | 70 | 150,531 | 48,231 | 1501 | 17 / 17 / 67 |
| 70 | blasts | 3049, 2140 | 1482 | 70 | 142,105 | 46,972 | 1442 | 17 / 17 / 50 |

Page B on the Mac. The memory of its two processes is the footprint of macOS:

| Minute | Part | Page, graphics process | WebAssembly | JS | Objects | Nodes | Video | Frame | Ping, ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | start | 2197, 2606 | 854 | 65 | 112,711 | 37,757 | 1354 | loading | 9 |
| 5 | drive back | 2633, 2745 | 1161 | 66 | 130,201 | 40,632 | 1560 | 17 / 50 / 200 | 7 |
| 10 | siege | 2418, 3005 | 1262 | 68 | 140,330 | 46,516 | 1572 | 33 / 50 / 67 | 23 |
| 15 | drive out | 2854, 2606 | 1262 | 68 | 109,601 | 35,288 | 1499 | 17 / 33 / 317 | 18 |
| 20 | siege | 3014, 2640 | 1262 | 68 | 114,147 | 35,248 | 1545 | 17 / 33 / 217 | 31 |
| 25 | same place | 2383, 3038 | 1262 | 68 | 138,146 | 46,142 | 1568 | 33 / 50 / 383 | 8 |
| 30 | drive back | 2606, 2620 | 1262 | 68 | 119,578 | 40,574 | 1497 | 17 / 33 / 50 | 32 |
| 35 | siege | 2619, 3000 | 1363 | 68 | 137,172 | 45,481 | 1552 | 33 / 50 / 117 | 20 |
| 40 | drive out | 3122, 2609 | 1363 | 69 | 116,260 | 37,376 | 1497 | 17 / 33 / 50 | 7 |
| 45 | siege | 2829, 2931 | 1363 | 69 | 144,106 | 47,835 | 1572 | 33 / 50 / 450 | 9 |
| 50 | tab hidden | 2541, 2381 | 1363 | 69 | 136,495 | 44,758 | 1529 | 33 / 67 / 450 | 6 |
| 55 | drive back | 3067, 2826 | 1363 | 69 | 131,880 | 42,236 | 1550 | 33 / 67 / 83 | 5 |
| 60 | walk | 2530, 2959 | 1363 | 69 | 143,732 | 47,446 | 1567 | 33 / 50 / 417 | 6 |
| 65 | drive back | 3155, 2908 | 1363 | 69 | 137,151 | 41,075 | 1641 | 33 / 67 / 183 | 22 |
| 70 | blasts | 2781, 2945 | 1363 | 69 | 144,428 | 47,817 | 1563 | 50 / 67 / 333 | 5 |

- The nodes without a parent stayed at 3 on page A and 0 on page B.
- The frame of 1583 ms at minute 35 came when other programs left 0.8 GB of free memory on the Linux computer.
- Most of the long frames on the Mac came from the pictures of the run. The longest frame of a minute had a median of 417 ms with a picture and 67 ms without one.
- The frame times did not grow from round to round.

## What grew

Both players stood at the same place at the end of each round:

| Round | Page A, WebAssembly | Page A, video | Page B, page | Page B, graphics | Page B, WebAssembly | Page B, video |
| --- | --- | --- | --- | --- | --- | --- |
| 2 | 1482 | 1429 | 2331 | 3037 | 1262 | 1568 |
| 3 | 1482 | 1371 | 2978 | 2857 | 1363 | 1487 |
| 4 | 1482 | 1386 | 2576 | 2867 | 1363 | 1503 |
| 5 | 1482 | 1425 | 2613 | 2898 | 1363 | 1541 |
| 6 | 1482 | 1411 | 2655 | 2977 | 1363 | 1540 |

These numbers have a limit. They follow the number of loaded tiles, 16 to 28.

One number had no limit: the memory that the engine uses inside the WebAssembly heap. The heap had free space, so its size did not show it. After the part of the tiles and the objects is taken out, 1.17 ± 0.05 MB stayed for each minute.

**Cause.** The fault is in Godot 4.7.2 without threads. `WorkerThreadPool::wait_for_group_task_completion` frees a finished group task only in a build with threads. A test page with an empty project lost 75 to 88 bytes for each group task, in the debug build and in the release build.

The game asked for about 180 of them in a second:

- The engine culls more than 1000 things with a group task, one for each frame.
- The 2D physics asks for two in each tick. The game has no 2D physics.

**Repair.** Two lines in `project.godot`. The 2D physics is `Dummy`, and the limit for culling with tasks is 65536 things. Without threads, the tasks gave no speed.

| Page A, a player who stands | Before | After |
| --- | --- | --- |
| Growth of the engine memory | 10.9 KB/s | 0.0 KB/s |

Then page A played three equal rounds of 7 minutes on the repaired build: tiles, shots, pages, walks, blasts with a restore, a siege. The engine memory at the end of the rounds was 885.5, 886.4 and 887.6 MB (1 MB = 1000 KB here).

## The sleeve

The left sleeve on the Mac was twisted in four of six pictures from the same place.

**Cause.** `Puppet.share_twist` came with [#81](https://github.com/edgarMeinart/Kalkune/pull/81). A forearm has two solutions that are half a turn apart. The function takes the one that is nearer to the last frame, so that the forearm does not jump in a reload. After some reloads and changes of the gun, the wrong solution stayed for as long as the gun was in the hand.

**Repair.** When no clip moves the arms, only the solution with the small turn is allowed. A test of 13 guns with all their clips and changes had 74 cases with the wrong solution before, and none after.

![The PKP after a reload, before and after](img/2026-12-28-long-evening/sleeve.webp)

## Both pages have the same world

- Compared at the start, after each round and at the end: doors, lamps, panes, holes, craters, trees, things, vehicles, curtains, siege and weather. All were the same. The clocks were at most 1 game second apart. Only the own quests of B were on page B alone, as they must be.
- The one difference of a sample each minute was one pane, while the tab of B was hidden. It was gone in the next sample.
- A hidden tab stands still. The car of the others was up to 1171 m away on it. After the tab came back, the car was at its place.
- After the hour, B left and a third player joined on the Mac. The world of the third player was the same. The map was restored just before that. In a rehearsal on Linux, a late player also got the same 3 holes, 3 craters and 10 panes.
- The server had no fault in its log. It refused 45 shots of the rifles. The probable cause is a command that had just moved the player.

## Sieges

389 of the dead fell. The two players died 51 times, with their duels.

| Round | 1 | 2 | 3 | 4 | 5 | 6 |
| --- | --- | --- | --- | --- | --- | --- |
| Three waves | won | not finished | won | lost in wave 3 | lost in wave 3 | won |

Commands turned the view of the players to the dead and brought the players near. They did not weaken the dead.

## Known limits

- **Round 2 is weaker than the others.** Page B had no input from minute 11 to minute 26. The mouse of the script left the window, and the Mac has no pointer lock without a window. This was a fault of the script. B moved the car 0.5 km only and did not fight.
- Chrome without a window on the Mac refuses the pointer lock. A stand-in in the page gave it to the game.
- About 1 MB for each round of 7 minutes still stays in the engine memory of page A during play. Its cause is not known. Nothing stays while the player stands.
- The release build cannot report its engine memory. The leak of the group tasks was measured there with the empty project, by the size of the heap.
- Clods of earth from a blast that makes no hole in a house stay after "Restore the map". The code of the old game keeps them too.
- A car at 80 km/h leaves Kalkūnes iela at the potholes near x −826 and x −640. They are 6 to 8 cm deep. It was not compared with the old game.
- Nobody listened to the sounds.

## Checks

- `tools/check.sh`: 102 tests of the worker and 4295 checks of the game passed. New: no half turn stays in the sleeve after the reload of the PKP. This check fails on the old code with 1.84 rad.
- The merged build in Chromium on Linux: a click on "Continue" in the menu and the reload of the PKP. The engine memory grew 0 KB in 30 s. No script failed.

## Files

`game/project.godot`, `game/players/puppet.gd`, `game/players/arms.gd`, `game/players/actor.gd`, `game/tests/test_players.gd`, `AGENTS.md`, `docs/parity.md`.
