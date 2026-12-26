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
| `audio` | `audio.js`, `ambience.js` | `play(sound: String, at: Variant = null, volume := 1.0)`, `step(surface, at)`; more below. |
| `fx` | `fx.js`, `rubble.js`, `pits.js` | `impact(at, normal, surface, w)`, `ricochet(at, normal, way, surface)`, `blood(at, way)`, `blast(at, kind, surface)`, `trail(from, to)`, `muzzle(at, way, w)`. |
| `territory` | `town.js`, `townWorker.js`, `detail.js`, `city.js`, `siteRoads.js`, `things.js` | The map outside the site. `ready_at(x, z) -> bool`, `ground(x, z) -> float`, `water_depth(at) -> float`, `address(from, to) -> String`. |
| `plants` | `trees.js`, `grass.js`, `reeds.js`, `treeFall.js`, `pond.js` | Trees, grass, reeds, willows, the water of the pond. |
| `destruction` | `destruction.js`, `terrain.js`, `plans.js`, `ground.js` | `blast(at, hole, crater, kind)`, `set_state(holes, craters)`, `restore()`, `in_hole(at) -> bool`. File `world/holes.gdshaderinc`. |
| `glass` | `glass.js`, `windows.js` | `shot(from, to) -> Array` (panes), `break_pane(index, at, way)`, `mend(index)`. |
| `players` | `actors.js`, `remote.js`, `ride.js`, `deathView.js` | The other players and the bodies. `hit(from, to) -> Dictionary` ({id, part, position}), `body(look) -> Node3D`. |
| `weapons` | `game.js`, `arsenal.*`, `ballistics.js`, `scope.js`, `attachments.js`, `devices.js`, `inventory.js`, `wheel.js`, `grenades.js`, `throwView.js` | The guns of the own player, bullets, rockets, C4, grenades, armor. |
| `vehicles` | `vehicles.js`, `drive.js`, `dent.js`, `dash.js`, `btr.js`, `btrGuns.js`, `tracks.js` | Moskvich and BTR-80. |
| `garages` | `garages.js` | The gates and the life of the garages. |
| `zombies` | `zombies.js`, `zombieNav.js`, `zombieActors.js`, `zombieKinds.js` | The siege. |
| `people` | `quests.js`, `shops.js` | People, talks, quests, dealers. |
| `hud` | `hud.js`, `glyphs.js`, `siegeHud.js` | `note(parts)`, `feed(parts)`, `hint(action, parts, text)`; more below. |
| `map` | `worldMap.js`, `mapWorker.js`, `signs.js`, HUD places of `main.js` | `place_of(at) -> String`, `address_of(house, seen) -> String`, `indoors(at) -> bool`, `show_map(on)`, `open`, `world_shown`. |
| `menu` | `menu.js`, `start.js`, `binds.js`, `i18n.js`, `lang/` | Entry, options, keys, languages. `text(key, params) -> String`; more below. |

Collision layers: 1 world, 2 door leaves, 4 panes, 8 players, 16 vehicles, 32 debris, 64 zombies, 128 things of the streets.

## The menu, the HUD and the sounds for the other modules

- **Texts**: `I18n.text(key, params)`, `I18n.plural(key, n)`, `I18n.named(russian)` (static, the same functions are in `menu`).
  All texts are in `game/menu/lang/`, the same keys for each language. `menu.language_changed` tells of a new language.
- **Keys**: a module reads the actions of the InputMap, never a key. `Binds` puts the keys of the player into the InputMap.
  `menu.key_label(action)` is the text for the screen.
- **Options**: `Options.opts` (volume, sensitivity, HUD) with `menu.options_changed`, `Options.gfx` (graphics) with
  `menu.graphics_changed`.
- **The mouse**: a page of a module calls `menu.take_mouse(self)` and later `menu.give_back(self)`; the menu then keeps the
  player still and catches the mouse again.
- **Parts** of a line of the HUD (`note`, `feed`, `hint`): a String is a text, a StringName is a pictogram, `{icon, cls}`,
  `{gun, cls}`, `{key: action}`, `{text, cls}` or a Control. `cls` has the words `ban`, `bad`, `dim`, `off`.
- **HUD states**: `body`, `gun`, `nades`, `slots`, `purse`, `acts`, `car`, `crew`, `sight`, `breath`, `air`, `dead`, `title`,
  `siege.show_state`, `siege.show_bosses`, `siege.show_raid`. The comment above each function in `game/hud/hud.gd` gives
  its fields. The HUD draws only when a value changes, so a module may call it each frame.
- **Sounds**: `audio.gd` has a function for each kind of event: `shot`, `foley`, `impact`, `ricochet`, `flyby`, `blast`,
  `deafen`, `submerge`, `loop` (a sound that stays, give it back with `release`), `walker(own)` (the steps of one body).
  `audio.play` takes a name of `game/audio/mix.json`. `load_siege()` loads the sounds of the zombies.
- **`usable(from: Vector3, to: Vector3) -> Dictionary`** of any module: the thing in front of the eye that key E uses, `{}` =
  nothing. `dist` (m) is necessary; `parts` and `text` are for the hint, `use: Callable` is what the key does. `main.gd` takes the nearest one.
- The map asks these functions when a module has them: `players.plan_dots()`, `plan_marks(z)`, `map_marks()`.
- `?debug` in the address starts without the menu and gives the page `k16(code)` (`game/core/probe.gd`).
