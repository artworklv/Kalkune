# Changelog

The newest entry is at the top. Each entry links to a page in [`changelog/`](changelog/) with the details and the screenshots.

## 2026-12-28

- Old asphalt shows its patches, cracks and tar seams, gravel and earth roads their loose stones, as in the old game. It rains in the court of the kindergarten. [Details](changelog/2026-12-28-old-asphalt.md)

## 2026-12-27

- For the makers of the models: `tools/walk.mjs` plays a block of houses or a junction without a window and tells what stops a player: a closed yard, a hole in the ground, a door that does not open, a room that nobody can enter. [Details](changelog/2026-12-27-walk.md)
- The live page is measured: a first visit takes about 38 s, a return visit 29 s. The loading gives the page a frame more often. [Details](changelog/2026-12-27-live-times.md)
- A puddle in the yard of the garages has no straight edges in rain and snow, and the step between two roofs is not a row of black dashes. [Details](changelog/2026-12-27-artefacts-puddles.md)
- The page does not grow any more while you play for a long time: three leaks are closed. The first rocket at a house does not make all houses vanish for some seconds. The last open rows were played: journeys with passengers, empty magazines, blasts at fence and rails. [Details](changelog/2026-12-27-accept-last.md)
- A thing whose shader is not ready is missing for some frames, and is never a flat black shape. [Details](changelog/2026-12-27-late-programs.md)
- Faults of the picture are gone: wires as rows of dots, dark triangles at level crossings, bright lines on the walls behind shut doors, black noise on doors in the light of the torch, stars through rain clouds, a flat moon. [Details](changelog/2026-12-27-artefacts-places.md)
- The world does not turn black at dusk any more, first of all the grass and the hands; the minimap has no white squares; the lawn does not jump while you drive, and no grass stands in the air under a spectator. [Details](changelog/2026-12-27-artefacts-motion.md)
- Walls, floors, houses, people and guns show their texels near the eye, as in the old game, and a first visit loads 147 MB in place of 266. [Details](changelog/2026-12-27-textures.md)
- The live page loads faster: the files come beside the building of the world, and a file that the host refuses comes at the next try. The frames are a quarter shorter, now below the old game. [Details](changelog/2026-12-27-live-load.md)
- Played as a guest, a host and a late guest: [a siege with every boss, won and lost](changelog/2026-12-27-accept-siege.md), [calls for help and journeys to their end](changelog/2026-12-27-accept-journeys.md), [21 minutes of two players with the same world on both pages](changelog/2026-12-27-accept-session.md). No new behaviour.
- No invisible wall stands on a road any more where it goes through a hedge, the zebras, lines and manholes do not flicker, and you go down into the shelter without a crouch. All 141 km of roads were walked. [Details](changelog/2026-12-27-places-2.md)
- The stairs of house 14 lead into its 3 basements: before, the way ended behind the rail. The houses, yards and roads of the site were looked at beside the old game by day and at night. [Details](changelog/2026-12-27-places.md)
- The hour is the same for all players also after a long loading or a hidden page; a restored map forgets its old holes; after the last life of a siege two texts no longer lie across each other. [Details](changelog/2026-12-27-clock.md)
- A crater in setts, pavers and gravel looks like its ground, not like earth. After a wrong code word you can type the next one at once, a spectator opens no doors, the list of deaths names every cause, and own kills and hits have their sounds. [Details](changelog/2026-12-27-accept-entry.md)
- The first visit takes 34 s in place of 60 s, 5 s less than the old game; a return visit takes 33 s, as the old game. The graphics card prepares the shaders while the world is built. [Details](changelog/2026-12-27-load.md)
- The road is not safe and you are not alone: ambushes in the fog, people who call for help on the radio and shoot beside you, a horde that comes to any place, journeys to find somebody's relatives, four old people to play. New keys: F uses, Q and E look round a corner, X fires the radio charges; your own changed keys stay. [Details](changelog/2026-12-27-protocol-17.md)
- The guns and the arms are no longer almost black in a lit room; no thumb stands in the sight of the SVD; the night sight works by day. Bullets fell fences, wickets and trees also when you play alone, and the others see your new gun at once. The first scorch mark and the first crater no longer stop the game. [Details](changelog/2026-12-27-guns-on-main.md)
- The page joins the server only when it draws in time, a worker keeps the link alive while the page stands still, and a link that breaks in the first 20 s comes back by itself: a first visit does not end in the menu any more. [Details](changelog/2026-12-27-link.md)
- The asphalt beside house 16 ends in a smooth line, not in teeth. The houses and sheds of the quarter have their plaster, brick, slate and sheet metal again: some roofs were white. The grass stays on the ground after a flight or a fall. [Details](changelog/2026-12-27-road-edge.md)
- Through a flat door you hear the neighbours of the right stair hall again: 129 of 240 flats had the hall of another house or none. The start has no more errors about the lamps. [Details](changelog/2026-12-27-flats.md)
- The first visit no longer stops: the shaders compile behind the loading page (1 minute, before: 3 minutes with one stop of 163 s). A frame takes 6 to 11 ms, near the old game. The houses of the territory have their paint again. [Details](changelog/2026-12-27-speed.md)

## 2026-12-26

- The vehicles are there: get into the Moskvich or the BTR-80 (key E), alone or with friends, drive, crash, turn over, drown, fire the two guns of the BTR and swim with it. The 117 garages open, and a blast tears their gates off. [Details](changelog/2026-12-26-vehicles.md)
- You can fight: 14 guns with their modules, the inventory (I) and the weapon wheel, bullets that drop and ricochet, the RPG-7, C4, hand grenades and smoke, with holes, dust, fire and light. [Details](changelog/2026-12-26-weapons.md)
- The siege is there: 10 waves of the dead come to house 16 with the Brute, the Siren and the Glutton; they climb fences, break doors and come up the stairs, lose heads, arms and legs, and fall as bodies. Six people of the yard talk with you and give quests, and four dealers sell guns, grenades and vests. [Details](changelog/2026-12-26-siege.md)
- The world has its light and its plants: the clock with 7 weathers, sun, moon and wet roads, 1756 lamps with switches, panels and meters, 1090 curtains, trees that lean and fall, grass, reeds and the pond. [Details](changelog/2026-12-26-environment.md)
- The game has its menu in English, Latvian and Russian, with the code word, the settings and your own keys; the HUD; the map of the territory and the floor plans (key M); and its sounds. Until all parts are there, a visitor of the page walks alone and does not join the players of the old game. [Details](changelog/2026-12-26-interface.md)
- The whole map is there: streets, fields, rivers, the lake, the sands, the city on the other bank. The tiles load round you. You can go into 580 houses; fences fall, gates open. [Details](changelog/2026-12-26-territory.md)
- Walls, floors and roofs break: a rocket or a C4 charge makes a hole that you walk or fall through, balconies break off and fall, the ground gets craters of earth, asphalt, stone or sand, gates and doors fly off, glass breaks and mends. The weapons come with the next parts; until then only a blast of the server makes a hole. [Details](changelog/2026-12-26-holes.md)
- The other players are there: the page joins the server of the old game, 8 looks walk, run, crouch, lie, climb, swim and jump with guns in their hands, doors open for all, hits leave wounds, the dead fall and your own view flies to the respawn. New for you: jump out of a window (Space), look round a corner (Q, X), rest the gun on a sill (V), swim, fly as a spectator. [Details](changelog/2026-12-26-players.md)
- The textures have their right colours and stay compressed on the GPU: they were too dark. The game loads faster and needs less video memory. [Details](changelog/2026-12-26-textures.md)
- You can walk: the yard, the flats, the stairs and the ladders of the 8 houses, with 2208 doors and hatches that open (key E). No other players and no weapons yet. [Details](changelog/2026-12-26-site.md)
- The port to Godot starts: the page loads the real model of the site from the files of the old game; the models are not in git. The game cannot be played yet. [Details](changelog/2026-12-26-foundation.md)
