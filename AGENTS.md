# AGENTS.md: Kalkune

The game "Kalkūnes iela 16" on Godot 4.7: a multiplayer first-person game in the browser, a port of the three.js game
[`kalkune-16`](https://github.com/edgarMeinart/kalkune-16). The goal (owner, 2026-12-26): the whole game, the whole map,
each mechanic works and is tested. GitHub Pages hosts it.

This file uses Simplified Technical English (ASD-STE100 style). Make each change in a separate git worktree (section 3).

## 1. Sources

| Path | Contents |
| --- | --- |
| Section 5 | The requirements of the owner, word for word from the old game. They apply here. |
| `docs/original-agents.md` | The `AGENTS.md` of the old game at commit `b6270311`: glossary, build decisions, directions, levels, protocol notes. Read the section of a subject before you port it. "Section 2x" in the requirements is a section of that file. |
| `docs/modules.md` | The modules of the game and what each one gives to the others. |
| `docs/parity.md` | Each requirement and mechanic with its state and its proof. A line is done only with a proof from the web build. |
| `kalkune-16` | The old code (`web/src/`), the Blender scripts and the source data. The models are made there. |
| `kalkune-16-server` | The game server (Rust). It stays; the port speaks its protocol. |

The skills and rules for game development are in `.claude/` of the directory above this repository: use `router` to find
the skill (`godot-gdscript`, `godot-shaders`, `godot-physics`, …). The engine reference is `docs/engine-reference/godot/` there.

## 2. Build decisions

1. Godot 4.7.2, GDScript with types, Compatibility renderer. The web has no other renderer and no C#.
2. No threads in the page: GitHub Pages cannot send the headers COOP and COEP. Code that only runs without a page may use a `Thread` (the link of the app, no. 14). Long work goes to a Web Worker of the page (`web/src/`). Use no `WorkerThreadPool` group task: without threads the engine never frees one (`changelog/2026-12-28-long-evening.md`). `project.godot` switches off the two that the engine makes itself.
3. The models are not in git. `models.lock.json` has the name, the SHA-256 and the size of each file; the files are assets of a GitHub release. The tiles of the territory come from the game host, as in the old game.
4. Godot cannot read `EXT_meshopt_compression`. The worker decodes it (`web/src/unpackGlb.js`).
5. `GLTFDocument` needs 169 s for `k16.glb`. A static model goes through `web/src/flattenGlb.js` and `game/core/glb.gd` (1.1 s). A model with a skeleton goes through `GLTFDocument`; for the characters `web/src/body.js` takes the clips out of the file first (they are 97 % of its accessors) and `game/players/bodies.gd` sets them as key arrays: 3.7 s → 0.6 s for both bodies on the desktop.
6. Godot has no `BatchedMesh`. The worker joins the meshes of one section and one material (`web/src/site.js`): 17.8 → 3.4 ms for a frame in the yard of house 16. A leaf of a door and a pane are vertices with a number; `game/world/site.gdshaderinc` turns or hides them after the texture `parts`.
7. The number of a door = its place in the list of `site.js`: the order of the houses, then `n` of the build. It must stay equal to the ranges of the server.
8. The clips of a body are mixed by `Puppet` (`game/players/puppet.gd`): an `AnimationTree` in the not deterministic mode takes a list of clips with times and weights, as the mixer of three.js. Do not build blend trees.
9. Measure frames only with `--headless=new --use-angle=gl --disable-gpu-vsync --disable-frame-rate-limit`: a browser window that is covered draws once in a second, and all waits for a frame take a second too.
10. Holes and craters are computed in the worker that built the site (`web/src/destruction/`). The cut is in the shader (`game/world/holes.gdshaderinc`) and in the faces of small collision bodies. A rule that changes in `plans.js` changes in the shader too: they are twins. `web/test/destruction.test.mjs` compares the rules with the old game; `tools/old_holes.mjs <web/src of kalkune-16>` runs the code of the old game and writes its answers again.
11. The crater map is one array texture: layer 0 finds the page (16 m) of a place, so it needs one texture unit and no window that follows the camera. A material takes at most 16 textures in WebGL 2, and the engine needs some of them. A Mac and Direct3D give a program 16, our test computer 32: `tools/effects.mjs` runs with the limits of a Mac and fails above 16. The engine always hears 32 (`web/src/glState.js`): else a material with 10 textures takes the unit of the depth. A run without a page (the app) has no such filter: a material that is drawn after the opaque things takes at most 9 textures there (`game/tests/texture_units.gd` counts them).
12. Only the published page (`PUBLISHED` in `game/net/net.gd`) and the app of the owner join the players. The owner decided on 2026-12-30 that the app may join (issue #277). The app of the owner is a build of `mac-app.yml` from `main` of this repository: `tools/app.sh` writes the run, the branch and the repository into its `version.json`, and `AppUpdate.is_official` reads them. Until the app and a browser played 30 minutes together in a test room, the app joins only a test room (`-- room=<name>`); the pull request with the proof of that test sets `APP_PLAYS` in `game/net/net.gd` to true. A build on another address, a build of a developer or of a branch, a test, the CI, a run of a workflow (also the check "The app starts" of `mac-app.yml`: `in_check()`), a page or an app without all modules of `MODULES` (`game/main.gd`), or one without the acceptance (`ACCEPTED`) never opens a link to the server of the players (`is_alone()` in `game/net/net.gd`). That server makes a page the owner of the zombies and the cars near it. A page that cannot move them would stop a siege or a car for all players of the old game. Such a visitor walks or flies alone: `mode` is "play" or "spec" as usual, but there is no `welcome`. Only a server on this computer takes an unfinished page. `net` finds the missing modules by their files: there is no switch to set. Do not go round this rule, and make each module work without `welcome`.
13. A crowd (the zombies) has no skeletons: the matrices of all bones for each frame of each clip are a texture, a body is one instance of a MultiMesh. Its cost on the thread of the game is its clock. A single body with a gun in its hands (`game/players/`) stays a skeleton.
14. The WebSocket lives in a worker (`web/src/link.js`), because the page can stand still for a minute while the graphics card compiles. Without a page (the app, the editor, the tests) it lives on a thread with the same rules (`Wire` in `game/net/link.gd`): on 2026-12-30 the first start in a window without a cache of shaders had one frame of 110 to 158 s on the test computer (`changelog/2026-12-30-app-players.md`). The thread speaks the WebSocket protocol itself: `WebSocketPeer` of the engine drops the last words of a server that ends the link (`stale`, `full`, `noroom`). The server closes a link without `join` after 10 s and a silent one after 30 s. Open a link only through `net.gd`: it waits until the page draws in time (`settled()`).
15. The game says only what sounds and where (`game/audio/audio.gd`); one of two players makes it heard, and `audio.gd` does not ask which one it holds. In the web build it is Web Audio of the page (`web/src/audio.js`, the graph and the numbers of the old game), not the mixer of Godot: that mixer has no convolution (its reverb rings like a metal room: #40), no HRTF, and without threads it stops with the frame. Add no `AudioStreamPlayer` to code that the web build runs. The app has no page: `game/audio/godot_sound.gd` has the same functions in the mixer of Godot, with one bus for each sound (the engine has no filter for one sound) and threads that read the files. Its echo is the library `native/k16sound.c` (`tools/sound_lib.sh`, a C compiler is all it needs): it convolves with the impulse responses of the page; do not use `AudioEffectReverb` for it (`changelog/2026-12-30-app-sound.md` has the measurement). A number that both players need is in `game/audio/graph.json`, and nowhere else. `game/tests/test_sound.gd` compares the app with the page (`tools/sound_ways.mjs` writes the numbers of the page).

## 3. Worktree, pull request, deployment

The rules of the owner for the old game (2026-12-22) apply.

1. Make all changes only in a separate git worktree on its own branch from a fresh `origin/main`: `git fetch origin && git worktree add ../Kalkune-<name> -b <topic>/<name> origin/main`. Do not edit, switch, pull, stash or reset the main checkout. Write no secrets in the repository. If a merge has a conflict in this file, keep the rules of both sides.
2. When the checks pass, add the changelog entry (section 4), commit, merge `origin/main` into the branch, run the checks again, push the branch and open a pull request. Then merge it (a merge commit).
3. Never use a force push. Never push to `main` directly.
4. Before the merge, make sure that the branch does not undo other changes: `git merge-base --is-ancestor origin/main HEAD`. Merge with `gh pr merge <n> --merge --match-head-commit <sha>`.
5. A push to `main` deploys (`pages.yml`). Order: models (`tools/models.mjs push`), server, client. After it, look at the live page.
6. Remove the worktree after the merge: `git worktree remove <path>` without `--force`.

### Checks

```sh
tools/check.sh          # unit tests of the worker, compile check and tests of the game
tools/build.sh          # the web build in build/web
tools/app.sh            # the app for a Mac, only on a Mac; on GitHub `mac-app.yml`, only when the owner asks for it
tools/sound_lib.sh      # the library of the echo of the app in build/native; check.sh and app.sh run it
```

### Several agents on one machine

The queue of the old game is for all: `../kalkune-16*/tools/agent_queue.py`. Take `chrome` before each browser that opens the
game, and `heavy` before a Blender build or `cargo build --release`. The rules are in `docs/original-agents.md`, section 5.9.

## 4. Changelog

Owner instruction of 2026-12-22. After each change, add an entry to the changelog, in the same pull request as the change.

1. Add one line at the top of `CHANGELOG.md`, below the heading of the date (`## YYYY-MM-DD`, the newest date first): what changes for the player or the developer, and the link `[Details](changelog/YYYY-MM-DD-<slug>.md)`.
2. Write the detail page `changelog/YYYY-MM-DD-<slug>.md`: what changes, the cause (for a fix), the changed files, the checks or measurements with their real numbers, the screenshots, the known limits, the links to the pull request and the issues. If the number of the pull request is not known yet, add its link in a second commit before the merge.
3. Put the screenshots in `changelog/img/YYYY-MM-DD-<slug>/` and show them in the detail page. For a visible change, show before and after from the same place. For a change that is not visible, write `No screenshots: the change is not visible.` Look at each screenshot before the commit.
4. Commit a screenshot as WebP or JPEG, never as PNG: at most 300 KB, at most 1920 px on the long side (`magick shot.png -resize '1920x1920>' -quality 85 shot.webp`).
5. Write no secrets, no host access data and no private data of the server or of players. Do not add the reference photos of the owner.
6. A change of the server repository gets its entry there. A change of only the changelog or of `AGENTS.md` needs no entry.
7. If a merge has a conflict in `CHANGELOG.md`, keep all entries of both sides. Do not merge a pull request without its entry.

## 5. Owner requirements


These requirements come from the owner. Do not change them without an instruction from the owner.

1. The house plan and the textures must agree with `Kalkuni16_plans.pdf`. Where the owner gives a different fact or plan, the owner wins.
2. The street doors: each entrance has 2 doors under the canopy. Walk to the house from the street. The left door opens to the stairs down to the basement. The right door opens to the stairs up to the 1st floor.
2a. The entrance looks like the owner's photo. Use photo-like textures. The photo shows these parts:
   - beige board doors in a panel of orange brick
   - a thin canopy with moss, on galvanized pipe posts
   - a pad from the porch to the curb, with a manhole
   - on the left, a bench of red-brown boards on concrete blocks
   - on the right, a light well with a grating, and weeds
2b. The windows and the balconies look like the owner's photos (`window_unit`, `build_balcony`, `flower_box`):
   - all windows of houses 16 and 20 are white (owner request): frame, outer sashes and inner sashes
   - a window 1.4 m wide or wider has 3 sashes (narrow, wide, narrow); a narrower window has 2
   - the window beside a balcony door has 2 equal sashes, as the balcony door
   - the 2 balcony screens have a gap at the middle post
   - about half of the balconies have 1 or 2 terracotta boxes of petunias on the front rail
3. The flats: stand on the landing and look at the door straight ahead. The flat on the right has 2 rooms. The flat straight ahead has 1 room. The flat on the left has 3 rooms. This order is the same in all sections and on all floors F1–F5.
4. The 3-room flat follows the owner's sketch (`THREE_ROOM`). The toilet and the shower are on the left of the corridor, immediately after the flat door. Each has its own door.
5. The 2-room flat follows owner plan "2А". The 1-room flat follows owner plan "1" (`WEST_FLATS`). The owner asked for a copy "1 в 1" of these plans.
6. The weather is late October in Latvia (`web/src/autumn.js`).
7. The game is multiplayer. On entry, the player types a name or selects the spectator mode. A Rust server holds up to 100 players. The server is a private repository (`edgarMeinart/kalkune-16-server`). A GitHub workflow deploys it to the host `vult`.
8. A new player has only the АК-74 and the СВД, one C4, four hand grenades (two F-1, two RGD-5), two Claymores and binoculars; he buys everything else (owner, 2026-12-30; before: all weapons). Armor lies in random flats. A player has 100 HP.
9. A spectator flies freely. The other players cannot see a spectator. A spectator cannot shoot, take items or open doors.
10. The page downloads the large files while the player is in the menu (owner, 2026-12-24; not with the data saver of the browser). It loads the code of the game and builds the world only after the player types a name or selects the spectator mode. With `?debug`, the page builds the world immediately.
11. A bazooka rocket makes a hole in a wall. A house does not collapse, and there is no percentage of destruction (owner instruction of 2026-12-21).
12. C4 has a timer and a radio detonator. The C4 and the detonator use a real model or a realistic generated model.
13. There are no cheats (owner instruction of 2026-12-21). The reserve ammo has no end, but a magazine has a limit. An empty magazine (or no rocket) is reloaded. The player selects the weapon with the number keys, or with a click of the middle mouse button: it shows a wheel with one sector for each weapon, with its icon and the rounds in its magazine, as in GTA V.
14. A player starts in the yard round the house, not in the house.

15. House 18 stands next to house 16, at the place that the geo data give. The owner's package `data/k18/` (start with `data/k18/AGENT.md`) gives its shape, its 5 entrances, basements, stairs, floors and loggias, and the look of its facades before the insulation project.
16. House 18, entrances: each of the 5 blocks has 2 doors. From the street, the left door opens to the stairs down to the basement. The right door opens to the stairs up.
17. House 18, flats (`data/k18/AGENT.md`, section 5, "USER_312"): stand on a landing and look into the house. The flat on the left has 3 rooms. The flat straight ahead has 1 room. The flat on the right has 2 rooms. This is the same in all 5 blocks and on all 3 floors.
18. The shooting is realistic, for all players: recoil moves the aim, the stance and the movement change the accuracy, the weapon sways, the player can hold the breath, and bullets drop and fly for a time (server change). The right mouse button aims down the sights. In the sights there is no crosshair. The SVD has a PSO-1 scope as a picture in the picture.
19. The graphics have realistic shaders: ambient occlusion, bloom, a blur outside the sights, light shafts, dynamic shadows and bump mapping. The page "Настройки" switches each one.
20. The game has a time of day and weather. All players see the same clock and the same weather.
21. Each flat has light: Soviet lamps with warm light, as near as possible to the owner's photos (`blender/ref/lights/`: a chandelier with 5 arms, 2 fluorescent ceiling lamps, a bare bulb in a carbolite socket). Other lamp kinds are permitted.
22. The lamps and the players cast shadows.
23. The walls have light switches.
24. Each stair hall has an electrical panel on each floor (owner's photo `blender/ref/lights/panel.png`), with a bulb above it. In houses 16 and 20 the panel is on the left of the door straight ahead for a player on the landing (owner's photo of 2026-12-21).
25. At night the light in the windows goes on by itself.
26. A shot at a lamp breaks it: its light goes off.
27. A shot gives light. The bazooka gives light 3 times: the flash of the launch, the light of the rocket in flight and the light of the blast. The grenade of the bazooka is a shaped charge (HEAT): its blast must look like the blast of a shaped charge.
28. House 20 (Kalkūnes iela 20) stands on the site, at the place that the geo data and the satellite image give. Its project is the project of house 16: it looks the same.
29. The roads of the site go as the geo data and the satellite image show them.
30. The ground of the site has its real relief, and each house stands at its real height on it (section 2d).
31. Houses 18 and 20 break as house 16: wall holes, craters (section 2e).
32. Houses 18 and 20 have lamps, wall switches and panels as house 16 (section 2e).
33. Each window of a room and of a kitchen has Soviet-style curtains. A player aims at a curtain and presses E to open or close it. All players see the same curtains.
34. House 14 (Kalkūnes iela 14) stands on the site, at the place of the house with this address. The owner's package `data/k14/` (start with `data/k14/AGENT.md`) gives its outline and the flats of the register. The owner's plans `Kalkunes14_Plans.pdf` (edition 02 of 21.12.2026, owner instruction of 2026-12-21: "вот как нужно") give its 3 through entrances (a street door in each brick tower, a yard door in a niche of the yard facade), its floors, its loggias, its basement and the look of both long facades. They replace `K14_Guide.pdf`.
34a. House 14 looks like the street photos (Google Street View, April 2024 and June 2026; owner instruction of 2026-12-22): the tower with 2 doors, the loggias, the colours. Exception of the owner: the end walls are brick, not yellow plaster. Where the photos and `Kalkunes14_Plans.pdf` differ, the photos win.
35. The flats of house 14 are exactly the flats of the plans of `Kalkunes14_Plans.pdf` (sheets 03–09; `data/k14/plan.json`, written by `tools/extract_k14.py`). Do not add rooms, walls or doors of your own.
36. The road next to house 14 goes on as the map shows it. The place where the road meets the house is level, as in real life.
37. House 14 has lamps, curtains and destruction in its flats, as the other houses (sections 2e and 2f).
38. The water tower of Randene (the owner's package `data/randene/`, real place 55.847499, 26.481990) stands on the site at the place and in the turn that the geo data give.
39. The road to the water tower goes from the existing roads as the map shows it. It is a dirt road with a dirt texture.
40. The water tower can be destroyed (holes). It has a vertical ladder inside.
41. A mobile mast stands on the top of the water tower, as on the owner's photo (`blender/ref/randene/mast.png`). At night a red light on it is on.
42. At the foot of the water tower stands a booth as on the owner's photo (`blender/ref/randene/booth_fence.png`). A metal fence goes round the water tower, with a gate that a player can open. The textures are as near as possible to the photos, with the rust.
43. House 22 (Kalkūnes iela 22, real place 55.847010, 26.484361) is made from the owner's package `data/k22/` (start with `data/k22/AGENT.md`). It stands where the geo data put it.
44. The roads to house 22 go from the existing roads as the map shows them. They are dirt roads with a dirt texture.
45. House 22 can be destroyed (holes). Its textures are optimized.
46. The yard of house 16 has a pond with willows round it, as on the owner's photo (`blender/ref/pond/photo.png`). The pond is at the owner's point 55.846246671667494, 26.485586484319875; the relief of the map gives its shore. The textures are real photo textures of Poly Haven.
47. In houses 16 and 20 the ladder to the attic hatch stands at the rail of the 5th floor landing, not in the middle of the landing (owner's photo of 2026-12-21). Each hatch has a lid that a player opens and closes. Each stair hall of each house has a ladder through a hatch to the roof (owner instruction of 2026-12-21).
48. The territory (owner instruction of 2026-12-21): the game world is the polygon 55.86731714,26.46506969 → 55.84280405,26.44062569 → 55.82321072,26.49389720 → 55.86545728,26.50715711 → 55.87877778,26.49613368 → 55.88243726,26.48404724 (closed). A concrete panel fence (the owner's photo: PO-2 panels with 4 rows of truncated pyramids on pillars) stands on the polygon. Outside the fence there is a simple forest.
49. Inside the fence: the real relief (the laser scan), the roads, railways, level crossings, rivers and ponds of the map, and every building of the geo registers (the cadastre, OpenStreetMap) as a placeholder house with simple Poly Haven textures, windows that light at night and minimal rooms behind the glass. The sheet of the map (key M) names the house (its address) a player looks at. The placeholder houses are closed (no doors that open). The water cannot be entered (an invisible wall on the shore).
50. The world streams in tiles round the player, in the background, with the smallest possible stall of a frame. The host `vult` serves the tiles. The game stays multiplayer. The camera sees 1200 m.
51. The territory does not break: no holes in the placeholder houses, the fence or the rails. (The fence = the concrete one on its border. The fences, posts and signs of the streets fall: requirement 85.)
52. The park behind house 16 (owner, 2026-12-22, the point 55.8459075, 26.4837063): in front of house 16 (behind its rear facade) grows a willow almost as high as the house; the park behind it is like a forest, dense, with trees higher than the 5-storey house. Make it as near to reality as possible, by Street View. Billboard trees as in the yard; the paths by the satellite image; a forest with dirt paths (no benches, no lamps). Show the owner how it looks before a commit.

53. Key M outside the houses shows the map of the whole territory inside the fence. Key 1: the relief (heights, contours, roads, buildings). Key 2: a heat map of the crowds of players, with nothing on it when there is no crowd. In a house, key M shows only the plan of this house.
54. Signs at all roads tell the player who leaves the detailed world: "Вы покидаете проработанный мир, далее генерационный слоп ИИ, но не переживайте, работы ведутся".
55. The cars (owner, 2026-12-22). A car that drives into water (pond, river, lake) stalls and stays there. An overturned car explodes after 10 s; everybody in it and near it dies; put back on its wheels it does not explode.
56. Shader grass (owner, 2026-12-22): in the park and in the fields, with few polygons, by the most efficient method, so that it has little effect on the FPS. The owner approved the look, also of the short lawns at the houses.
56. A car that hits a tree, a building or another car at speed bends where it was hit. From 60 km/h its occupants fly out through the windshield, or in a side impact through the side (the doors fly off). The same rules apply to the car that was hit. The damage of a thrown player goes with the speed; a survivor lies for about 1 s and gets up.
58. The garages (owner, 2026-12-22): the garages north of house 14 as on the map and on Street View, with the car ramp (эстакада) and the pipe fence along the road. The gates open. Inside is a lamp (different lamps in different garages) with a switch.
59. The life of the garages (owner, 2026-12-22): while the players do not see them, some garages open or close, and a car stands in some of them (its size must fit). In the evening an open garage has its light on.
60. More weapons (owner, 2026-12-22): ТТ, Desert Eagle, АС ВАЛ, M16A4, АКС-74У, MP5, РПК-74М, ПКП «Печенег», M249, with models, clips and sounds. A player carries 2 main weapons, a pistol, the RPG-7 and C4, chosen in the inventory at any time. (Until 2026-12-30 all weapons were free; now requirement 8 names the start kit.)
61. Each weapon can be modified in the inventory (key I): sights, suppressor and more modules, with pros and cons. All players see and hear them. The sights are modelled by us.
62. A player can lie down (key Z). A gun with a bipod opens it when the player lies; shooting is then easier.
63. The lake Mičurinieša ezers (owner, 2026-12-22, the point 55.828290920112295, 26.48994984827833): its banks in the greatest detail, with water, transparency, reeds, the trees and the dachas round it, and the fences. Transfer all that the sources show (photos, drawings, satellite images). The poles of the street lines stand on the grass at the edge of the road, not on the road. The reeds are drawn as the plants of TES Skyrim (crossed planes).
64. The quarter (owner, 2026-12-22): the real buildings at the points that the owner gave, as near as possible to Street View, the laser scan and the register, with their insides and lights. The invented inside of the shelter stays.
65. Carpets (owner, 2026-12-22): Soviet carpets as on the owner's 2 photos, on the floor in the living rooms and on the wall in the bedrooms, with pixel-style detail so that they are cheap to draw.
66. The sands (Пески; owner, 2026-12-22, the point 55.83682685116155, 26.495719960140306): a legendary place. Details by Google Street View: the pillars, the reinforcement, the sand, the railway, the bushes, the relief. New bushes and trees are made for this place.
67. The garages can be destroyed (owner, 2026-12-22).
68. The yards (owner, 2026-12-22, the point 55.84582370461014, 26.485548625990283): add the objects that the map and Street View show round this point and that the model does not have, with the details of the yards. The pictures of 2011 are the source (the owner: not older than 2011). Do not add a house a second time. The buildings can be destroyed, and have rooms and light.
69. The detailed streets (owner, 2026-12-22): the streets round the site are modelled one after the other from Google Street View: Kalkūnes iela, Nīderkūni, Lower Kalkūni, Randene, Grīva, the north. Each house that Street View shows can be entered: rooms with a logical plan, lamps, doors, furniture; it breaks. Sheds, garages and houses without a photo get a better facade only. The requirements 49 (closed houses) and 51 (nothing breaks) hold only for the houses that are not detailed yet.
70. The look of the detailed houses and streets: the year 2011 with the spirit of the USSR.
71. The main criterion of the detailed streets: no z-fighting, no overlapping faces, no artefacts. They block a merge; the FPS does not. The textures are small (512 px walls and ground, 256 px furniture).
72. The roads have their real type and surface (owner, 2026-12-22): asphalt, gravel, dirt, slabs; potholes; a dirt road has ruts, a gravel road has loose stone.
73. A field is modelled from the aerial photo and with a rich imagination (owner, 2026-12-22): no empty lawns.
74. The car is the original model of the Moskvich (owner, 2026-12-22): the sedan 2140 SL of the source, not the wagon that an earlier script cut out of it. Do not change its shape. It has few triangles, but looks as the original (owner, 2026-12-22): `build_car.py` measures the distance of the source from the light mesh (99.9 % within 4 mm) and fails above it. The steering wheel and the dash look as in the real 2140 SL, with needles for the speed and the engine speed (owner, 2026-12-22). The space bar brakes, the left Shift is the handbrake. At a steady speed the gearbox does not shift, and the engine sounds steady.

75. The menus and the HUD (owner, 2026-12-22): a menu with the entry, the settings and a section of the key combinations; the HUD has a minimum of text and a maximum of icons; no look of a typical generated page. The entry is only the name, no password. The number of the health always shows. The minimap stays. The name of the place shows only on the map (key M).
76. The windows (owner, 2026-12-23): a player at a window sees the key Space with a pictogram and can jump out; whole glass breaks. At a window he can also put the gun on the sill ("сошки"), so that the spread is small.
77. The death (owner, 2026-12-23): as in GTA V, the camera goes up from the body and flies to the place of the respawn.
78. A chosen time of day or weather (owner, 2026-12-23): the time runs quickly to the chosen hour, and the weather changes in the same quick way.
79. The characters have a full, realistic animation for each action that a player can do (owner, 2026-12-23): check all actions and make the missing ones.
80. The loading (owner, 2026-12-24): it must be short and must not stop the tab. The textures are pixelated near the eye, as the carpets: 256 px, the guns and their modules 512 px (decision 97). In the first minutes a blast shows its fire and its debris at once, and the hole appears some seconds later; the game does not stop.
81. The city on the other bank (owner, 2026-12-24): where a wood stood beyond the Daugava, Daugavpils is visible from the river bank, and it shines at night. The heating plant, the road bridge, the railway bridge, the cathedral of Boris and Gleb and the churches beside it are models after Street View (section 2u). The requirement 48 (a wood outside the fence) holds for the other sides.
82. The tyres leave marks (owner, 2026-12-24): when a car brakes, and in other cases.
83. No square patch on the ground that looks like a puddle (owner, 2026-12-24).
84. A player can look round a corner as in other shooters, with an animation (owner, 2026-12-24).
85. The fences, lamp posts and signs can be knocked down, and the gates and wickets open (owner, 2026-12-24), the same for all players.
86. A blast leaves a crater on each hard surface (owner, 2026-12-26). The kind of the surface counts: asphalt, setts, earth and so on. The particles of the blast must fit it.
87. The world map looks as the map of an AAA game, not as a geographic map; its heat map stays (owner, 2026-12-26). This replaces "Key 1: the relief" of requirement 53.
88. There are places where a player buys weapons (owner, 2026-12-26). All guns but the АК-74 and the СВД have a `price` in `arsenal.json` (2026-12-30); the modules stay free.
89. There are hand grenades with an animation of the throw (owner, 2026-12-26).
90. There is a BTR: its model, its inside, its weapons under the control of the driver or the crew, as in AAA games (owner, 2026-12-26).
91. The trees bend and fall when a car or the BTR drives into them, and lean when somebody shoots at them, as in a war; a tree that leans goes lower when a vehicle drives over it. The size of the vehicle and the thickness of the tree count (owner, 2026-12-26).
92. The zombie siege: waves come out of the fields to the houses of the site, many bodies (thin, fat, torn), sounds, clips, ambushes, bosses. A raid is announced, a timer runs, and at its end the dead howl (section 2ab).
93. Quests, events and talks with the people of the yard that a language model writes, played by the server (section 2ac). The key is a secret of the server repository and never in the client.
   Note, 2026-12-28: the owner removed the people of the yard, their talks and their chores (#91, #98, #99). The missions and the calls for help stay.
94. The languages English, Latvian and Russian, English first. The choice of the language is the first page, without flags (section 2ad).
95. A player has a name and a code word; the browser remembers the sign-in (section 2ad).
96. The dead attack without a warning on the way: a local fog, a howl, silence, figures; the player has a chance to turn back (section 2ae; owner, 2026-12-26).
97. In different parts of the map people call for help and shoot at the dead; a mark on the map, a signal rocket; the players save them (section 2ae; owner, 2026-12-26).
98. There are old people among the characters (owner, 2026-12-26).
99. A horde is unexpected: it does not change the time of day and can come anywhere, also because of a place (section 2ab; owner, 2026-12-26).
100. Journeys: somebody asks to look after a relative far away, to fetch, to save; what is there is found on the spot (section 2ac; owner, 2026-12-26).
101. The Claymore is a mine with its own realistic model, icon and radius (owner, 2026-12-30, #282): it kills in an arc of 60° to its front, not through walls.
102. Fast travel is a thing from the shop: the player picks a place on the world map. The way there looks the same as after a death (`DeathFlight`) (owner, 2026-12-30, #283).
103. The health comes back slowly, and only some time after the last damage: hard, but fair (owner, 2026-12-30, #284). The numbers are in `data/field.json` of the server.
104. Each player has binoculars from the start (owner, 2026-12-30, #285).
105. An artillery strike comes on call. How a shell sounds depends on the distance from the listener to the impact. **A strike is possible only on infected or partly freed land, never on free land** (owner, 2026-12-30, #286).
106. All icons have one style: the pixel pictures of `tools/icons.py` with one palette (owner, 2026-12-30, #287). A new thing gets its icon there.
107. A shell of the artillery that hits a house breaks it where it hits (owner, 2026-12-30): one on the roof opens the roof and the storey below it, one beside a wall opens that wall. The BTR rolls over all zombies but the bosses, also those that crawl, forward and back.

