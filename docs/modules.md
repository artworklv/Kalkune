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
| `territory` | `town.js`, `townWorker.js`, `detail.js`, `city.js`, `siteRoads.js`, `things.js` | The map outside the site. `ready_at(x, z) -> bool`, `ground(x, z) -> float`, `water_depth(at) -> float`, `address(from, to) -> String`. |
| `plants` | `trees.js`, `grass.js`, `reeds.js`, `treeFall.js`, `pond.js` | Trees, grass, reeds, willows, the water of the pond. |
| `destruction` | `destruction.js`, `terrain.js`, `plans.js`, `ground.js` | See "Holes, craters, glass" below. File `world/holes.gdshaderinc`. |
| `glass` | `glass.js`, `windows.js` | See "Holes, craters, glass" below. |
| `players` | `actors.js`, `remote.js`, `ride.js`, `deathView.js` | The other players and the bodies. `hit(from, to) -> Dictionary` ({id, part, position}), `body(look) -> Node3D`. |
| `weapons` | `game.js`, `arsenal.*`, `ballistics.js`, `scope.js`, `attachments.js`, `devices.js`, `inventory.js`, `wheel.js`, `grenades.js`, `throwView.js` | The guns of the own player, bullets, rockets, C4, grenades, armor. |
| `vehicles` | `vehicles.js`, `drive.js`, `dent.js`, `dash.js`, `btr.js`, `btrGuns.js`, `tracks.js` | Moskvich and BTR-80. |
| `garages` | `garages.js` | The gates and the life of the garages. |
| `zombies` | `zombies.js`, `zombieNav.js`, `zombieActors.js`, `zombieKinds.js` | The siege. |
| `people` | `quests.js`, `shops.js` | People, talks, quests, dealers. |
| `hud` | `hud.js`, `glyphs.js`, `siegeHud.js` | `note(parts)`, `feed(parts)`, `hint(text)`. |
| `map` | `worldMap.js`, `mapWorker.js`, `signs.js`, HUD places of `main.js` | Map, minimap, place names. |
| `menu` | `menu.js`, `start.js`, `binds.js`, `i18n.js`, `lang/` | Entry, options, keys, languages. `text(key, params) -> String`. |

Collision layers: 1 world, 2 door leaves, 4 panes, 8 players, 16 vehicles, 32 debris, 64 zombies, 128 things of the streets.

## Holes, craters, glass

The rules and the geometry are in the worker that built the site (`web/src/destruction/`; without a page: the same code in a
process of Bun, `native.js`). `game/destruction/cutter.gd` asks it with JSON and gets a Pack with all that changed.

`destruction`:

- `blast(at, hole, crater, kind, jet) -> int`: a blast of the server. `kind`: `&"heat"` (rocket), `&"c4"`, `&"brute"`, `&"car"`. The pieces fly at once, the hole comes some frames later. Returns the kind of the ground that it dug (0 earth, 1 asphalt, 2 sett, 3 paver, 4 concrete, 5 gravel, 6 sand, 7 a crater), else −1. `digs(at, radius) -> bool` asks only.
- `set_state(holes, craters)`, `restore(house := -1)`. The events `welcome` and `rebuild` of module `net` call them.
- `in_hole(at) -> bool`, `sdf(at) -> float` (m to the nearest hole, negative inside), `dug(x, z) -> bool`, `surface(x, z) -> float`, `is_free(x, z) -> bool`, `ground_kind(at, radius) -> int`, `crater_list()` ({at, radius, bowl, kind}).
- `await faces_near(at, radius)`: the triangles there after the cut (marks on walls). `await cut(faces, holes, slab)`: a body of a house of the territory without its holes.
- `quake(at, power)`: the camera shakes. `debris.throw(kind, at, speed, size)`, `shapes` ({mesh, material} of each piece).
- `warm(materials)`: compiles the shaders of materials before they are needed. `give_rules(material, house)`: a material of `Site.material()` that is made later.
- Signals `hole_made(house, at, radius)`, `crater_made(at, radius, bowl, kind)`, `restored(house)`; `gates.gate_torn(index)`: a gate of the garages flew off. A lamp, a mark or a curtain in a hole asks `in_hole` or `sdf` after them.
- The physics has the holes: each ray, body and player meets what is left. The body meta `ground` = the kind of the ground (100 = a curb), `pit` = the soil of a crater.
- A shader of the ground: `#include "res://world/holes.gdshaderinc"`, then `if (dug(game_at, 0.45, cover)) discard;` and `mix(color, thrown(game_at, crater_tone), cover)`. It uses one texture unit. `holed()` is only for the materials of `Site.material()`.
- From `territory`: `ground_grid(x, z)`, `blocks()`, `tile_loaded(key, rect)`, `tile_unloaded(key)`; a body of its ground has the metas `ground` and `tile` and one `ConcavePolygonShape3D`.

`glass` (the number of a pane = that of the server):

- `shot(from, to) -> Array` of {index, position, t, door}, the nearest first; `first_pane(from, to)`; `panes_near(at, radius)` (in sight of a blast); `leaf_open(door, from, to)`: the way goes through the glass opening of a leaf; `is_broken(index)`.
- `break_pane(index, at, way, power := 1.0, from := null, clear := false)`, `knock_out(index)`, `mend(index)`, `set_broken(list)`. The events `welcome`, `mend` and `smash` call them. Signals `broke(index, at, still)`, `mended(index)`.
- `window_at(feet, forward) -> Dictionary`, {} = none: `index`, `centre`, `along` (unit, along the sill), `out` (unit, the way through), `width`, `height`, `dist` (m to the glass), `lat` (the place along `along`, beside a bar), `sill` (game height), `rest` (a gun can lie there), `jump` (the way is free), `land` (the feet behind it), `town` (a pane of the territory). `window_point(win, out, lat, up)`, `window_gone(win)`, `smash(win, at, way)`.
- From `territory`, if it has them: `panes_near(feet, radius) -> Array` of {town: true, index, centre, along, normal, width, height} and `smash(index, way)`.
