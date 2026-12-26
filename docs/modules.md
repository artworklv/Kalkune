# The modules of the game

`game/main.gd` loads the site and starts the modules in the order of `MODULES`. A module is `game/<name>/<name>.gd`: a `Node`
with `func setup(world: World) -> void` (it may wait). It finds the others with `world.module(&"fx")`, which is `null` while
that module is not in the project: a module must work without the others. A module changes only its own directory, its own
tests (`game/tests/test_<name>.gd`) and its own shader file. Units: metres, seconds, radians, the game axes of the old game
(x east, y up, z = plan y). All numbers of the game (damage, speed, sizes) come from the old code, not from memory.

| Module | Old files | Gives |
| --- | --- | --- |
| `net` | `net.js`, `profile.js` | Protocol of the server. Signals `opened`, `closed`, `event(ev: Dictionary)`, `snapshot(data: PackedByteArray)`, `cars(data)`, `zombies(data)`; the frames of types 3, 4, 5 come as `event`. `send(ev: Dictionary)`, `send_bytes(data)`, `my_id: int`, `welcome: Dictionary`, `mode: String` ("menu", "play", "spec"), `alive: bool`, `play(name, look, access)`, `spectate()`. Doors: `set` of table `door` in both directions. |
| `environment` | `autumn.js`, `vertexLight.js` | `hour: float`, `night: float` (0..1), `wet: float`, `wind: Vector3`, `sun: DirectionalLight3D`, `set_clock(hour, rate, weather)`. Shader globals `env_*`. File `world/weather.gdshaderinc`. |
| `lamps` | `lights.js`, `beacon.js`, `curtains.js` | Lamps, switches, panels, meters, curtains. `flash(at, kind, strength)`, `break_lamps(at, radius) -> Array`, `usable(from, to) -> Dictionary`. File `world/lamplight.gdshaderinc`. |
| `audio` | `audio.js`, `ambience.js` | `play(sound: String, at: Variant = null, volume := 1.0)`, `step(surface, at)`. |
| `fx` | `fx.js`, `rubble.js`, `pits.js` | `impact(at, normal, surface, w)`, `ricochet(at, normal, way, surface)`, `blood(at, way)`, `blast(at, kind, surface)`, `trail(from, to)`, `muzzle(at, way, w)`. |
| `territory` | `town.js`, `townWorker.js`, `detail.js`, `city.js`, `siteRoads.js`, `things.js` | The map outside the site. `ready_at(x, z) -> bool`, `ground(x, z) -> float`, `water_depth(at) -> float`, `address(from, to) -> String`; `built(x, z)`, `room_at(at) -> {house, name}`, `aim_house(from, to) -> int`, `usable(from, to) -> {kind, open, wait, dist, use}`, `use(from, to)`, `ground_grid(x, z)`, `blocks()`, `stream(x, z, r)`; for weapons `shot(from, to, damage)`, `blast(at, radius, own, hole)`, `add_hole(at, radius)`, `glass_between(from, to)`; for cars `things.drive(…)`, `velocity`. Signals `tile_loaded(key, rect)`, `tile_unloaded(key)`. Bodies have the metas `surface`, `ground`, `tile`. File `territory/town.gdshaderinc`. |
| `plants` | `trees.js`, `grass.js`, `reeds.js`, `treeFall.js`, `pond.js` | Trees, grass, reeds, willows, the water of the pond. |
| `destruction` | `destruction.js`, `terrain.js`, `plans.js`, `ground.js` | `blast(at, hole, crater, kind)`, `set_state(holes, craters)`, `restore()`, `in_hole(at) -> bool`. File `world/holes.gdshaderinc`. |
| `glass` | `glass.js`, `windows.js` | `shot(from, to) -> Array` (panes), `break_pane(index, at, way)`, `mend(index)`. |
| `players` | `actors.js`, `remote.js`, `ride.js`, `deathView.js` | The other players and the bodies. `hit(from, to) -> Dictionary` ({id, part, position}), `body(look) -> Node3D`. |
| `weapons` | `game.js`, `arsenal.*`, `ballistics.js`, `scope.js`, `attachments.js`, `devices.js`, `inventory.js`, `wheel.js`, `grenades.js`, `throwView.js` | The guns of the own player, bullets, rockets, C4, grenades, armor. |
| `vehicles` | `vehicles.js`, `drive.js`, `dent.js`, `dash.js`, `btr.js`, `btrGuns.js`, `tracks.js` | Moskvich and BTR-80. |
| `garages` | `garages.js` | The gates and the life of the garages. |
| `zombies` | `zombies.js`, `zombieNav.js`, `zombieActors.js`, `zombieKinds.js` | The siege. |
| `people` | `quests.js`, `shops.js` | People, talks, quests, dealers. |
| `hud` | `hud.js`, `glyphs.js`, `siegeHud.js` | `note(parts)`, `feed(parts)`, `hint(text)`. |
| `map` | `worldMap.js`, `mapWorker.js`, `signs.js`, HUD places of `main.js` | Map, minimap, place names. |
| `menu` | `menu.js`, `start.js`, `binds.js`, `i18n.js`, `lang/` | Entry, options, keys, languages. `text(key, params) -> String`. |

Collision layers: 1 world, 2 door leaves, 4 panes, 8 players, 16 vehicles, 32 debris, 64 zombies, 128 things of the streets, 256 the shore where nobody goes on.
