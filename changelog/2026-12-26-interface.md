# The menu, the HUD, the maps and the sounds

Date: 2026-12-26. Pull request: [#9](https://github.com/edgarMeinart/Kalkune/pull/9).

## What changes

- **Menu** (`game/menu/`): the first page asks for the language (English, Latvian, Russian). Then: name and code word, the look in the peephole, Play and Spectate, the page of the keys, the settings (graphics, sound, mouse, screen, language, profile), the pause, the time and the weather, the restore of the map, the button of the siege. Mouse and keyboard both work: arrows, Enter, Tab, Esc.
- The site downloads while the player types his name. A bar shows the progress. When the load takes too long for the browser to catch the mouse, the button Start asks for one more click.
- **Keys**: each action gets another key or mouse button. When another action has the key, the two change places. The keys stay in the browser.
- **HUD** (`game/hud/`): body with health and armor, gun, rounds, grenades, money, slots, feed, notes, hints, the arc toward the shooter, breath, air, the panels of the car and the BTR with its sight, the death screen, the countdown, the wave and the bosses of the siege.
- **Maps** (`game/map/`): key M shows the map of the territory outside (relief, key 2: crowds of players, way point, icons) and the floor plan in a house. The minimap shows the same. The line at the top names the place: entrance, floor, flat, room, or the address of the house.
- **Signs** stand at the roads that leave the detailed world. With the map of today no road needs one: the land behind all 13 places is modelled. The old game shows none for the same reason.
- **Sounds** (`game/audio/`): the sounds of the old game with its mix table. Steps by the floor, doors, shots by the distance, a wall between the source and the ears, the reverb of a room and of the yard, deafness after a blast, the sound under water, wind, rain, birds, traffic, the life in the flats.

## A visitor of the live page is alone for now

The server of the players makes each page the owner of the zombies and the cars near it. This version cannot move them yet, so a siege or a car would stand still for the players of the old game. While a module of the list `MODULES` is missing, the page opens no link to that server: Play and Spectate work without it, the doors open only for the visitor, and a line says that the version is not finished and that he is alone. Name and code word are not asked for, because no server could check them. When all modules are there, the page joins by itself. A server on the own computer works as before (`game/net/net.gd`, `is_alone()`).

## How it works

- The page decodes the Ogg files to 16-bit samples, and Godot mixes them itself (`default_playback_type.web=0`). The samples of the browser know no effects, so they cannot do the filter behind a wall, the reverb or the levels of the buses. The sounds of the siege load only at its start.
- `web/src/mapWorker.js` draws the relief of the map in a worker.
- `web/src/loader.js`: the text for a lost graphics card in the language of the player, in place of the English message of the engine.
- Changed outside of the four directories: `game/main.gd` (menu first, download behind it, key E takes the nearest thing), `game/player/player.gd` (sensitivity, invert, crouch as a switch, the view stands while the map is open), `game/world/site.gd` (which doors turned), `game/net/net.gd` (the rule above), `game/territory/territory.gd` (key E now goes through `main.gd`), `game/core/files.gd`, `game/core/world.gd`, `game/project.godot`, `web/src/site.js`, `web/src/unpackWorker.js`.

## Checks

- `tools/check.sh`: green. Own tests: `test_map.gd` (300 points in 3 languages: name of the place, house and level equal to the functions of the old game), `test_menu.gd` (keys with conflicts, storage, languages), `test_interface.gd` (the four modules together in the real site: start, pause, steps by the floor, door sounds, a wall that muffles, deafness, map and plan, siege, death screen).
- All 2148 texts (716 keys in 3 languages) are equal to those of the old game.
- Side by side with the old game in Chromium: first page, keys, graphics, mouse in 3 languages at 1280 × 720 and 1920 × 1080; the other pages of the settings in English at 1280 × 720. HUD states at the same two sizes: siege and wave in 3 languages, the others in English (they have almost no text).
- With real keys and mouse on a local server: name and code word, Play, the walk through a flat door, the plan, the pause, a changed key and a conflict, the sign-in after a reload. No error in the console.
- The sounds play: the peak of the bus Master was −200 dB before the first sound, then −19 dB in the yard, −31.9 dB in a flat. `door_open`, `step_wood` and `step_concrete` were counted at the door, on the parquet and on the asphalt.

- No link to the players: with a hook of the constructor `WebSocket` and the list of the browser, the page without `?server` made none in Play (walk, the right street door with key E), in Spectate (7 s of flight and waiting, longer than the retry of 3 s), with `?join` and with a foreign `?server`. The same hook saw the link to a local server. The browser could reach no other computer in these runs.
- The territory: key E opens the street door of house 4891 and turns a lamp in it on, each with its hint.
- The data saver: with it, no model was asked for before Play; without it, three were.

| Yard of house 16, 1280 × 720, median frame | Before | Now |
| --- | --- | --- |
| Quiet machine; "before" has no modules `net` and `players` | 4.7 ms | 5.1 ms, 5.2 ms |
| With other programs on the GPU; "before" = main with pull request 7 | 9.2 ms, 13.0 ms | 13.0 ms, 6.6 ms |

The second row shows only the noise. In one session the frame took 6.6 ms with these modules and 7.7 ms with them switched off, so their cost is below what this machine can measure now.

One text is new: `net.alone`. Texts that nothing uses: `load.failed` and `load.shaders` (the engine has no such step), `net.connecting` (a pictogram shows it). The texts of `kit`, `shop`, `quests`, most of `siege` and of the cars wait for their modules.

## Screenshots

Left: the old game. Right: this one.

![](img/2026-12-26-interface/pages-lv-ru.webp)
![](img/2026-12-26-interface/hud.webp)
![](img/2026-12-26-interface/hud-siege.webp)
![](img/2026-12-26-interface/maps.webp)

This one only: the code word and the sign-in after a reload, the pause, the hint of a door, a changed key, the crowd of 6 players.

![](img/2026-12-26-interface/play.webp)

A sign, placed by a test command, because no road has one now.

![](img/2026-12-26-interface/sign.webp)

The visitor alone: the door without a name, the walk, the spectator; the last one: a door of the territory with a local server.

![](img/2026-12-26-interface/alone.webp)

## Known limits

- The HUD states of guns, cars, BTR and siege were shown with test commands. The real values come with the modules `weapons`, `vehicles` and `zombies`.
- The page of the time and the weather and the switches of the graphics change the picture only with the module `environment`. The button Loadout needs `weapons`.
- One of the runs with a local server ended with "No connection to the server" while other programs used the whole machine. It did not come again, and its cause is not known.
- Not tried in the browser yet: the restore of the map, the button of the siege, a wrong code word, the view and the sound under water, the sounds of the siege, the notice for a lost graphics card.
- The sounds were measured, not heard by a person. Their balance needs an ear.
- The scale bar of the map is longer than in the old game: there it showed 100 m for about 67 m.
