# State of the port

Each requirement of the owner (`AGENTS.md`, section 5) with its state. `done` needs a proof from the web build: a
screenshot, a measured number or a test that plays it. `part` names what is missing. Two requirements can have the same
number, as in the source.

| No. | Requirement | State | Proof, or what is missing |
| --- | --- | --- | --- |
| 1 | The house plan and the textures must agree with `Kalkuni16_plans.pdf`. Where the owner gives a different fact … | open | |
| 2 | The street doors: each entrance has 2 doors under the canopy. Walk to the house from the street. The left … | part | The right door leads up: changelog/2026-12-26-site.md. The left door is not walked yet. |
| 2a | The entrance looks like the owner's photo. Use photo-like textures. The photo shows these parts: | open | |
| 2b | The windows and the balconies look like the owner's photos (`window_unit`, `build_balcony`, `flower_box`): | open | |
| 3 | The flats: stand on the landing and look at the door straight ahead. The flat on the right has 2 rooms. The … | open | |
| 4 | The 3-room flat follows the owner's sketch (`THREE_ROOM`). The toilet and the shower are on the left of the … | open | |
| 5 | The 2-room flat follows owner plan "2А". The 1-room flat follows owner plan "1" (`WEST_FLATS`). The owner … | open | |
| 6 | The weather is late October in Latvia (`web/src/autumn.js`). | done | The 7 weathers of autumn.js, leaves, lawn of October, wet surfaces: changelog/2026-12-26-environment.md |
| 7 | The game is multiplayer. On entry, the player types a name or selects the spectator mode. A Rust server holds … | part | 2 pages on one local server see each other (changelog/2026-12-26-players.md). The entry with a name is module `menu`. A first visit keeps its link: 14 of 14 starts (changelog/2026-12-27-link.md). |
| 8 | Each player spawns with all weapons (pistol, assault rifle, rifle, bazooka, C4). Armor lies in random flats. … | open | |
| 9 | A spectator flies freely. The other players cannot see a spectator. A spectator cannot shoot, take items or … | part | Flight through walls, no doors, no state to the others: test_movement.gd, test_net.gd. The entry is module `menu`. |
| 10 | The page downloads the large files while the player is in the menu (owner, 2026-12-24; not with the data … | done | The site downloads behind the first page, with the data saver only after Play, both in the web build: changelog/2026-12-26-interface.md. |
| 11 | A bazooka rocket makes a hole in a wall. A house does not collapse, and there is no percentage of destruction … | done | Rocket hole, C4 hole, floor hole in the web build; the rules are those of the old game (test): changelog/2026-12-26-holes.md. The gun is of module `weapons`. |
| 12 | C4 has a timer and a radio detonator. The C4 and the detonator use a real model or a realistic generated … | done | Radio, timers of 5 to 30 s, defusing, the model of the old game: changelog/2026-12-26-weapons.md. |
| 13 | There are no cheats (owner instruction of 2026-12-21). The reserve ammo has no end, but a magazine has a … | done | Magazines with a limit, reload, keys 1 to 5, the wheel; the debug commands work on a local server only: changelog/2026-12-26-weapons.md. |
| 14 | A player starts in the yard round the house, not in the house. | open | |
| 15 | House 18 stands next to house 16, at the place that the geo data give. The owner's package `data/k18/` (start … | open | |
| 16 | House 18, entrances: each of the 5 blocks has 2 doors. From the street, the left door opens to the stairs … | open | |
| 17 | House 18, flats (`data/k18/AGENT.md`, section 5, "USER_312"): stand on a landing and look into the house. The … | open | |
| 18 | The shooting is realistic, for all players: recoil moves the aim, the stance and the movement change the … | done | Recoil, spread by stance and movement, sway, breath, bullets with gravity and drag, the PSO-1 as a picture in the picture; the numbers against the old code: test_weapons.gd, changelog/2026-12-26-weapons.md. |
| 19 | The graphics have realistic shaders: ambient occlusion, bloom, a blur outside the sights, light shafts, … | part | Ambient occlusion, bloom, sight blur, light shafts, tone curve, wet roads: changelog/2026-12-26-environment.md. The blur waits for the sights of `weapons`. |
| 20 | The game has a time of day and weather. All players see the same clock and the same weather. | part | Clock, sky, sun, moon, 7 weathers; the messages `env` of the server are read: changelog/2026-12-26-environment.md. A weather of another player came to the page on a local server. The rate of the clock was not compared on two pages. |
| 21 | Each flat has light: Soviet lamps with warm light, as near as possible to the owner's photos … | done | 1756 lamps, each lit in the same hours as in the old game (test_lamps.gd): changelog/2026-12-26-environment.md |
| 22 | The lamps and the players cast shadows. | part | The 3 nearest lamps and the sun cast shadows, also of the own player: changelog/2026-12-26-environment.md. Other players: not looked at. |
| 23 | The walls have light switches. | done | Key E at a switch in the web build: changelog/2026-12-26-environment.md |
| 24 | Each stair hall has an electrical panel on each floor (owner's photo `blender/ref/lights/panel.png`), with a … | done | Panel, leaves, meters with key E in the web build: changelog/2026-12-26-environment.md |
| 25 | At night the light in the windows goes on by itself. | done | Test with 12 hours against the old code: test_lamps.gd, changelog/2026-12-26-environment.md |
| 26 | A shot at a lamp breaks it: its light goes off. | part | A bullet of the test breaks a lamp (test_lamps.gd). The guns call it; not looked at in the web build. |
| 27 | A shot gives light. The bazooka gives light 3 times: the flash of the launch, the light of the rocket in … | part | The 3 lights of the rocket and the shaped charge: changelog/2026-12-26-weapons.md. |
| 28 | House 20 (Kalkūnes iela 20) stands on the site, at the place that the geo data and the satellite image give. … | open | |
| 29 | The roads of the site go as the geo data and the satellite image show them. | open | |
| 30 | The ground of the site has its real relief, and each house stands at its real height on it (section 2d). | open | |
| 31 | Houses 18 and 20 break as house 16: wall holes, craters (section 2e). | done | changelog/2026-12-26-holes.md: both houses in the web build, 6000 points of each house as in the old game. |
| 32 | Houses 18 and 20 have lamps, wall switches and panels as house 16 (section 2e). | part | Lamps, switches and panels of houses 18 and 20: test_lamps.gd counts and lights them (changelog/2026-12-26-environment.md). Not looked at in the web build. |
| 33 | Each window of a room and of a kitchen has Soviet-style curtains. A player aims at a curtain and presses E to … | done | 1090 curtains, key E in the web build: changelog/2026-12-26-environment.md |
| 34 | House 14 (Kalkūnes iela 14) stands on the site, at the place of the house with this address. The owner's … | open | |
| 34a | House 14 looks like the street photos (Google Street View, April 2024 and June 2026; owner instruction of … | open | |
| 35 | The flats of house 14 are exactly the flats of the plans of `Kalkunes14_Plans.pdf` (sheets 03–09; … | open | |
| 36 | The road next to house 14 goes on as the map shows it. The place where the road meets the house is level, as … | open | |
| 37 | House 14 has lamps, curtains and destruction in its flats, as the other houses (sections 2e and 2f). | part | Destruction: changelog/2026-12-26-holes.md. Lamps and curtains: test_lamps.gd; not looked at in the web build. |
| 38 | The water tower of Randene (the owner's package `data/randene/`, real place 55.847499, 26.481990) stands on … | open | |
| 39 | The road to the water tower goes from the existing roads as the map shows it. It is a dirt road with a dirt … | open | |
| 40 | The water tower can be destroyed (holes). It has a vertical ladder inside. | part | Holes in the web build: changelog/2026-12-26-holes.md. The ladder past a hole is proven only by test_destruction.gd, not yet in the web build. |
| 41 | A mobile mast stands on the top of the water tower, as on the owner's photo (`blender/ref/randene/mast.png`). … | part | The red light of the mast is on from dusk to dawn: changelog/2026-12-26-environment.md. The mast is part of the site model. |
| 42 | At the foot of the water tower stands a booth as on the owner's photo … | open | |
| 43 | House 22 (Kalkūnes iela 22, real place 55.847010, 26.484361) is made from the owner's package `data/k22/` … | open | |
| 44 | The roads to house 22 go from the existing roads as the map shows them. They are dirt roads with a dirt … | open | |
| 45 | House 22 can be destroyed (holes). Its textures are optimized. | done | changelog/2026-12-26-holes.md: a hole in the web build, 6000 points as in the old game. |
| 46 | The yard of house 16 has a pond with willows round it, as on the owner's photo … | done | Pond, duckweed, the willows with swaying boughs, wading depth: changelog/2026-12-26-environment.md |
| 47 | In houses 16 and 20 the ladder to the attic hatch stands at the rail of the 5th floor landing, not in the … | part | Ladder and hatch of house 16, section A: test_site.gd. The other houses are not walked yet. |
| 48 | The territory (owner instruction of 2026-12-21): the game world is the polygon 55.86731714,26.46506969 → … | done | 370 of 370 tiles in the web build, the fence and the wood outside: changelog/2026-12-26-territory.md. |
| 49 | Inside the fence: the real relief (the laser scan), the roads, railways, level crossings, rivers and ponds of … | part | All tiles with their ground, roads, rails, waters and houses; address by `address()`: changelog/2026-12-26-territory.md. The name on the map needs module `map`. |
| 50 | The world streams in tiles round the player, in the background, with the smallest possible stall of a frame. … | done | 40 m/s through loading tiles in the web build, median 2.6 ms, longest work 13 ms: changelog/2026-12-26-territory.md. |
| 51 | The territory does not break: no holes in the placeholder houses, the fence or the rails. (The fence = the … | part | Holes only in detailed houses: test_territory.gd. Not tried with a rocket in the web build. |
| 52 | The park behind house 16 (owner, 2026-12-22, the point 55.8459075, 26.4837063): in front of house 16 (behind … | part | The trees, the forest floor and the lawn of the park: changelog/2026-12-26-environment.md. The other wishes of this point were not looked at. |
| 53 | Key M outside the houses shows the map of the whole territory inside the fence. Key 1: the relief (heights, … | part | Map, both layers with 6 players, way point, address in the web build: changelog/2026-12-26-interface.md. The icons of cars and BTRs: module `vehicles`, not looked at on the large map. |
| 54 | Signs at all roads tell the player who leaves the detailed world: "Вы покидаете проработанный мир, далее … | part | No road needs a sign with the map of today, as in the old game; the look was seen with a test command: changelog/2026-12-26-interface.md. |
| 55 | The cars (owner, 2026-12-22). A car that drives into water (pond, river, lake) stalls and stays there. An … | done | Pond: the engine stops, the cabin fills, the doors stay shut until it is full; the BTR swims in the lake at 8.8 km/h: changelog/2026-12-26-vehicles.md. |
| 56 | Shader grass (owner, 2026-12-22): in the park and in the fields, with few polygons, by the most efficient … | done | Lawns, park and forest floor, blades as geometry with 3 levels: changelog/2026-12-26-environment.md |
| 56 | A car that hits a tree, a building or another car at speed bends where it was hit. From 60 km/h its occupants … | done | A wall, another car, a birch and a thick tree at 25 and 60 km/h; the driver flies out: changelog/2026-12-26-vehicles.md. |
| 58 | The garages (owner, 2026-12-22): the garages north of house 14 as on the map and on Street View, with the car … | done | 117 boxes with their gates and cars: changelog/2026-12-26-vehicles.md, test_garages.gd. |
| 59 | The life of the garages (owner, 2026-12-22): while the players do not see them, some garages open or close, … | done | The server opens boxes and moves their cars, 2 pages show the same: changelog/2026-12-26-vehicles.md. |
| 60 | More weapons (owner, 2026-12-22): ТТ, Desert Eagle, АС ВАЛ, M16A4, АКС-74У, MP5, РПК-74М, ПКП «Печенег», … | done | 14 guns with clips and arms, 2 main guns, a pistol, the RPG-7 and C4: changelog/2026-12-26-weapons.md. The sounds are in the module `audio`. |
| 61 | Each weapon can be modified in the inventory (key I): sights, suppressor and more modules, with pros and … | done | Sights, muzzle, underbarrel, side, magazine, ammo, finish, 3 stored kits: changelog/2026-12-26-weapons.md. |
| 62 | A player can lie down (key Z). A gun with a bipod opens it when the player lies; shooting is then easier. | done | A lying player opens the bipod: the picture in changelog/2026-12-26-weapons.md. The others see him lie: changelog/2026-12-26-players.md. |
| 63 | The lake Mičurinieša ezers (owner, 2026-12-22, the point 55.828290920112295, 26.48994984827833): its banks in … | done | The lake with its bed, banks, dachas, fences, reeds and water, beside the old game from the same places: changelog/2026-12-27-road-edge.md, changelog/2026-12-26-territory.md. |
| 64 | The quarter (owner, 2026-12-22): the real buildings at the points that the owner gave, as near as possible to … | open | |
| 65 | Carpets (owner, 2026-12-22): Soviet carpets as on the owner's 2 photos, on the floor in the living rooms and … | open | |
| 66 | The sands (Пески; owner, 2026-12-22, the point 55.83682685116155, 26.495719960140306): a legendary place. … | done | The pillars, the railway, the relief, the bushes and trees, beside the old game from the same places: changelog/2026-12-27-road-edge.md, changelog/2026-12-26-territory.md. |
| 67 | The garages can be destroyed (owner, 2026-12-22). | done | A blast tears the gate off and opens the box: changelog/2026-12-26-vehicles.md. |
| 68 | The yards (owner, 2026-12-22, the point 55.84582370461014, 26.485548625990283): add the objects that the map … | open | |
| 69 | The detailed streets (owner, 2026-12-22): the streets round the site are modelled one after the other from … | done | All 691 interiors loaded in the web build, a player walks into house 4891 with key E: changelog/2026-12-26-territory.md. |
| 70 | The look of the detailed houses and streets: the year 2011 with the spirit of the USSR. | done | The models of the old game: changelog/2026-12-26-territory.md. |
| 71 | The main criterion of the detailed streets: no z-fighting, no overlapping faces, no artefacts. They block a … | part | 27 places beside the old game, 13 of them tested for flicker with a step of 6 mm: no fault left: changelog/2026-12-27-road-edge.md. Not each street was walked. |
| 72 | The roads have their real type and surface (owner, 2026-12-22): asphalt, gravel, dirt, slabs; potholes; a … | done | Asphalt, dirt, slabs, gravel of the measured roads: changelog/2026-12-26-territory.md. |
| 73 | A field is modelled from the aerial photo and with a rich imagination (owner, 2026-12-22): no empty lawns. | done | Fields and gardens with their grass, bushes and trees, beside the old game: changelog/2026-12-27-road-edge.md. |
| 74 | The car is the original model of the Moskvich (owner, 2026-12-22): the sedan 2140 SL of the source, not the … | done | The sedan with its cabin, instruments and doors: changelog/2026-12-26-vehicles.md. |
| 75 | The menus and the HUD (owner, 2026-12-22): a menu with the entry, the settings and a section of the key … | part | Pages, keys and HUD states beside the old game: changelog/2026-12-26-interface.md. The page of the weapons comes with `weapons`. |
| 76 | The windows (owner, 2026-12-23): a player at a window sees the key Space with a pictogram and can jump out; … | done | The jump, the sill and the glass that stops, breaks and mends: test_movement.gd, test_destruction.gd (changelog/2026-12-26-holes.md). In the web build with real keys: the hint with its pictogram, the jump out of house 16, the gun on the sill (changelog/2026-12-27-link.md). |
| 77 | The death (owner, 2026-12-23): as in GTA V, the camera goes up from the body and flies to the place of the … | done | The flight in the web build: changelog/2026-12-26-players.md |
| 78 | A chosen time of day or weather (owner, 2026-12-23): the time runs quickly to the chosen hour, and the … | part | The clock runs forward in 3.5 to 7 s with racing clouds: test_environment.gd. Not yet played from the page of the menu in the web build. |
| 79 | The characters have a full, realistic animation for each action that a player can do (owner, 2026-12-23): … | part | All clips of the old game play for the others: changelog/2026-12-26-players.md, test_players.gd. Swimming in the Laucesa and in the lake, the air under water: changelog/2026-12-27-link.md. The first-person clips are module `weapons`. |
| 80 | The loading (owner, 2026-12-24): it must be short and must not stop the tab. The textures are pixelated near … | part | The bar and the button Start: changelog/2026-12-26-interface.md. A first visit takes 60 s, longest frame 1.4 s: changelog/2026-12-27-speed.md. It is not short yet. |
| 81 | The city on the other bank (owner, 2026-12-24): where a wood stood beyond the Daugava, Daugavpils is visible … | done | The city by day and at night, with its lights in the river: changelog/2026-12-26-territory.md. |
| 82 | The tyres leave marks (owner, 2026-12-24): when a car brakes, and in other cases. | done | Braking, sliding, soft ground, earth on the road: changelog/2026-12-26-vehicles.md, test_vehicles.gd. |
| 83 | No square patch on the ground that looks like a puddle (owner, 2026-12-24). | open | |
| 84 | A player can look round a corner as in other shooters, with an animation (owner, 2026-12-24). | part | Keys Q and X, a wall stops the head: test_movement.gd; the bodies of the others lean: changelog/2026-12-26-players.md |
| 85 | The fences, lamp posts and signs can be knocked down, and the gates and wickets open (owner, 2026-12-24), the … | part | In the web build: a gate and a wicket open with key E (changelog/2026-12-27-road-edge.md), a car fells 2 panels (changelog/2026-12-26-vehicles.md), a fence falls after a blast (changelog/2026-12-26-territory.md). Bullets: test_territory.gd. A local server gives doors and switches to all. |
| 86 | A blast leaves a crater on each hard surface (owner, 2026-12-26). The kind of the surface counts: asphalt, … | part | Earth, asphalt, sand and a pit in the web build: changelog/2026-12-26-holes.md. Sett, paver, concrete and gravel: only the test. Dust, pieces, pits and rubble by the kind: changelog/2026-12-26-weapons.md. |
| 87 | The world map looks as the map of an AAA game, not as a geographic map; its heat map stays (owner, … | done | Relief and heat of 6 players in the web build, beside the old game: changelog/2026-12-26-interface.md. |
| 88 | There are places where a player buys weapons (owner, 2026-12-26). This replaces "all weapons are free" of … | part | The four dealers, the page and buying in the web build: changelog/2026-12-26-siege.md. The gun in the hand and on the counter waits for module `weapons`. |
| 89 | There are hand grenades with an animation of the throw (owner, 2026-12-26). | done | F-1, RGD-5 and smoke with the throw of the old game: changelog/2026-12-26-weapons.md. |
| 90 | There is a BTR: its model, its inside, its weapons under the control of the driver or the crew, as in AAA … | done | Cabin, crew, turret, 2 guns, swimming: changelog/2026-12-26-vehicles.md, test_vehicles.gd. |
| 91 | The trees bend and fall when a car or the BTR drives into them, and lean when somebody shoots at them, as in … | part | A car and the BTR fell and flatten trees, a thick one leans and stops the car: changelog/2026-12-26-vehicles.md, test_plants.gd. A tree that bullets lean was not looked at in the web build. |
| 92 | The zombie siege: waves come out of the fields to the houses of the site, many bodies (thin, fat, torn), … | part | Waves 1 to 3 with the Brute, two players, the way into house 16 in the web build: changelog/2026-12-26-siege.md. The Siren, the Glutton and the hole of the Brute were not seen in action. |
| 93 | Quests, events and talks with the people of the yard that a language model writes, played by the server … | part | Six talks, a quest to its reward in the web build: changelog/2026-12-26-siege.md. The texts of the language model were not seen (no key on the test server). |
| 94 | The languages English, Latvian and Russian, English first. The choice of the language is the first page, … | done | The first page, 716 texts in each language equal to the old game: changelog/2026-12-26-interface.md. |
| 95 | A player has a name and a code word; the browser remembers the sign-in (section 2ad). | part | Code word and sign-in after a reload in the web build: changelog/2026-12-26-interface.md. A wrong code word was not tried in the browser. |
