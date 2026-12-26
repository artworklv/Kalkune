# The modules of the game

`game/main.gd` loads the site and starts the modules in the order of `MODULES`. A module is `game/<name>/<name>.gd`: a `Node`
with `func setup(world: World) -> void` (it may wait). It finds the others with `world.module(&"fx")`, which is `null` while
that module is not in the project: a module must work without the others. A module changes only its own directory, its own
tests (`game/tests/test_<name>.gd`) and its own shader file. Units: metres, seconds, radians, the game axes of the old game
(x east, y up, z = plan y). All numbers of the game (damage, speed, sizes) come from the old code, not from memory.

| Module | Old files | Gives |
| --- | --- | --- |
| `net` | `net.js`, `remote.js`, `profile.js` | Protocol of the server. Signals `opened`, `closed(reason)`, `mode_changed(mode, problem)` (text keys of the old game or ""), `welcomed`, `event(ev: Dictionary)`, `snapshot(data: PackedByteArray)`, `cars(data)`, `zombies(data)`; the frames of types 3, 4, 5 come as `event`. `send(ev: Dictionary)`, `send_bytes(data)`, `send_car(frame)`, `send_part(kind, index, value)` (tables `sw`, `panel`, `meter`, `curtain`), `my_id: int`, `welcome: Dictionary`, `mode: String` ("menu", "play", "spec"), `alive: bool`, `play(name, look, access)`, `spectate()`, `leave()`, `forget()`, `profile: Profile`, `signed`, `ping: float` (ms, −1 = none), `time: float` = the server time to show in this frame (for `Track`, `PoseTrack`). The others set: `weapon`, `kit`, `device` (`weapons`), `language` (`menu`), `seated`, `lean` (`vehicles`). It sends the own state at 30 Hz. Doors: `set` of table `door` in both directions, `gates`. |
| `environment` | `autumn.js`, `vertexLight.js`, `resolution.js` | The clock and the weather: `hour`, `abs` (hours since the first midnight), `goal`, `clock: String`, `rushing`, `night` (0..1), `wet`, `rain`, `fog`, `weather` (id), `wind: Vector3`, `light: Color` (linear, for smoke), `exposure`, `sun: DirectionalLight3D`. `set_env({hour, rate, weather}, now, run)`, `choose({hour, weather})` (a player: the clock runs there), `set_clock(hour, rate, weather)`, `set_graphics(options)`, `set_aim(a, scoped, lens_radius)`. The 3D picture is in its SubViewport `view`. Shader globals `env_*`. Files `world/weather.gdshaderinc` (`env_surface`, `ENV_OUTPUT`), `world/light.gdshaderinc`, `world/mirror.gdshaderinc`. `Lit.from(material)` = a standard material in the light of the game; `EnvironmentWeather.row(name)`, `.dress(material, name)`. |
| `lamps` | `lights.js`, `beacon.js`, `curtains.js` | Lamps, switches, panels, meters, `curtains`. `flash(at, kind, strength, also) -> Object` (`position`, `gain`, `end()`), `usable(from, to) -> {kind, i, parts, use, dist, on}`, `lamp_at(at) -> PackedInt32Array`, `lamps[i].lit`, `units`, `windows()`. Damage: `shot(from, to)`, `blast(at, radius, hole)` -> `{l, m}` for the server, `break_list({l, m}, way)`, `break_lamps(at, radius) -> Array`, `rebuild(house)`. File `world/lamplight.gdshaderinc` (`lamp_surface`, `lamp_yard`); `world/lamp_rules.gdshaderinc` comes from `tools/lamp_rules.mjs`. |
| `audio` | `audio.js`, `ambience.js` | `play(sound: String, at: Variant = null, volume := 1.0)`, `step(surface, at)`. |
| `fx` | `fx.js`, `rubble.js`, `pits.js` | `impact(at, normal, surface, w)`, `ricochet(at, normal, way, surface)`, `blood(at, way)`, `blast(at, kind, surface)`, `trail(from, to)`, `muzzle(at, way, w)`. |
| `territory` | `town.js`, `townWorker.js`, `detail.js`, `city.js`, `siteRoads.js`, `things.js` | The map outside the site. `ready_at(x, z) -> bool`, `ground(x, z) -> float`, `water_depth(at) -> float`, `address(from, to) -> String`. |
| `plants` | `trees.js`, `grass.js`, `reeds.js`, `treeFall.js`, `pond.js`, `props.js`, `furniture.js` | Trees, grass, reeds, willows, the water, the furniture of the planner. `add_trees(key, rows)`, `add_reeds`, `add_ground(key, meshes)` and `remove_*` for the tiles; `shot(from, to, damage) -> {tr}`, `wall(from, to) -> float`, `blast(at, radius, own)`, `vehicle(id, kind, own, mass, pose, velocity, delta) -> Vector3` (each vehicle in each physics step), `set_vehicles([[place, nose, kind]])` (the lawn under them), `set_sight(half field)`, `water_depth(at)`, `trees_near(x, z, reach)`. Static: `plants/water.gd` `material("river"/"lake"/"flow")`. |
| `destruction` | `destruction.js`, `terrain.js`, `plans.js`, `ground.js` | `blast(at, hole, crater, kind)`, `set_state(holes, craters)`, `restore()`, `in_hole(at) -> bool`. File `world/holes.gdshaderinc`. |
| `glass` | `glass.js`, `windows.js` | `shot(from, to) -> Array` (panes), `break_pane(index, at, way)`, `mend(index)`. |
| `players` | `actors.js`, `ride.js`, `deathView.js` | The other players and the bodies. `list: Dictionary[int, RemotePlayer]`, `get_player(id)`, `name_of(id)`, `online()`, `crowd()`, `plan_dots()`, `living() -> Array[Dictionary]`, `hit(from, to, skip_vehicle) -> Dictionary` ({id, part, position, dist}), `struck(id, part, at, way, w)`, `fired(id, w)`, `muzzle(id)`, `blasted(at)`, `planted(id)`, `act(name)` (Actor.ACTS), `mods(id, w)`, `body(look) -> Node3D`, `first_person(look) -> Arms` (`pose(gun, idle_t, still, clip, clip_t, w)`), `vest_item()`, `throw_data()`, `set_shadows(on)`. Signals `killed(by, id, w)`, `died(by, w, seconds)`, `revived`, `hurt(by, damage, way)`, `grade(gray, flash)`. It asks `weapons` for `fitted(w, mods)` and `held_model(name)`; `vehicles` for `pose(c)`, `kind(c)`, `flood(c)`, `seat_pose(c, s, lean)`, `foot_points(c, s)`, `exit_point(c, s)`, `facing(c, s)`, `hold_door(c, s, seconds)`, `lower_window(c, s, down)`, `throw_point(c, s, way, v)`. |
| `weapons` | `game.js`, `arsenal.*`, `ballistics.js`, `scope.js`, `attachments.js`, `devices.js`, `inventory.js`, `wheel.js`, `grenades.js`, `throwView.js` | The guns of the own player, bullets, rockets, C4, grenades, armor. |
| `vehicles` | `vehicles.js`, `drive.js`, `dent.js`, `dash.js`, `btr.js`, `btrGuns.js`, `tracks.js` | Moskvich and BTR-80. |
| `garages` | `garages.js` | The gates and the life of the garages. |
| `zombies` | `zombies.js`, `zombieNav.js`, `zombieActors.js`, `zombieKinds.js` | The siege. |
| `people` | `quests.js`, `shops.js` | People, talks, quests, dealers. |
| `hud` | `hud.js`, `glyphs.js`, `siegeHud.js` | `note(parts)`, `feed(parts)`, `hint(text)`. |
| `map` | `worldMap.js`, `mapWorker.js`, `signs.js`, HUD places of `main.js` | Map, minimap, place names. |
| `menu` | `menu.js`, `start.js`, `binds.js`, `i18n.js`, `lang/` | Entry, options, keys, languages. `text(key, params) -> String`. |

The own player (`game/player/player.gd`, `world.player`; `main.js`) reads `glass` (windows), `territory` and `plants`
(`water_depth(at)`) and `weapons` (`sensitivity`, `move_factor`, `aiming`, `view_offset`, `wheel_open`, `page_open`, `sill_gun()`). Its
fields for all: `position` (the feet), `velocity`, `yaw`, `pitch`, `crouched`, `prone`, `on_floor`, `on_ladder`, `peek` (−1 left .. 1 right),
`swims`, `under`, `air` (s, 20 = full), `mounted` and `sill` (the gun lies on a sill, m over the feet, else NAN), `window` (the window before
him, {} = none), `flies` (spectator), `active` (the keys work), `punch` (the view after a hit).

`?debug` in the address gives `kalkune.debug(command)` (`game/net/debug.gd`; on a server of this computer `{"run": code}` runs a GDScript expression on the `world`), `?join=<name>&look=<n>` enters without the menu and
`?server=<ws url>` or the environment variable `KALKUNE_SERVER` selects a server.

Collision layers: 1 world, 2 door leaves, 4 panes, 8 players, 16 vehicles, 32 debris, 64 zombies, 128 things of the streets,
256 trunks round the player, 512 trunks that stop a vehicle.

## Rules of the light

- Compatibility adds a light with a shadow after the conversion to sRGB. `world/light.gdshaderinc` corrects this, but the shader
  cannot see which light it has. So `light_specular` is 1 for a light with a shadow and 0.5 for a light without one.
- Models of other modules get their materials from `Lit.from(material)`: the lamps of the rooms, the fog and the sky of the game.
- A shader of a module ends with `ENV_OUTPUT(at, color, rough, metal, sky, lamp)`; its colours are linear.
