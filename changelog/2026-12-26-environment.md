# The clock, the weather, the lamps, the plants

Date: 2026-12-26. Pull request: [12](https://github.com/edgarMeinart/Kalkune/pull/12)

## What changes

- `environment` (`autumn.js`, `vertexLight.js`, `resolution.js` of the old game): the clock, 7 weathers that blend in 20 s, the path of the sun and the moon, the sky with clouds and stars, the height fog, rain and sleet that stay out of the houses, surfaces that get wet in 20 s and dry in 3 minutes, puddles, leaves, the lawn of October, the tone curve of the old game. A chosen hour or weather comes in 3.5 to 7 s with racing clouds. The graphics options of the old menu.
- `lamps` (`lights.js`, `beacon.js`, `curtains.js`): 1756 lamps with the same evenings as in the old game, a light grid of the rooms (no light goes through a wall), switches, panels with a leaf that turns, meters that take the power of a flat, broken lamps, the short lights of shots, the 3 nearest lamps with shadows, halos in the fog, the red light of the water tower, 1090 curtains in 13 fabrics. Key E works on all of them. The tables go to the server and come from it.
- `plants` (`trees.js`, `treeFall.js`, `grass.js`, `reeds.js`, `pond.js`, `props.js`, `furniture.js`): 1859 trees and bushes of 16 kinds with near models and far pictures, blades of grass as geometry, reeds, the pond with its willows and duckweed, the furniture of the room planner. A tree leans, breaks and falls by vehicles, blasts and bullets with the numbers of the old game.
- For the other modules: `Lit.from(material)`, `ENV_OUTPUT` and the rules of the light in `docs/modules.md`. The bodies of the players use them now.
- The vertex colour of the ground is no paint: it is the distance to the border of two materials, or dust, or a colour, by the material (`env_surface` in `world/weather.gdshaderinc`). The placeholder shader multiplied it: the roads were black and the lawn got dark at the curb.
- `game/main.gd`: the page draws nothing while it loads, and the workers begin with the files of all modules at once. After the load one mesh of each shader is drawn once (`warm_up`), so the first lamp of the evening does not stop the picture.

The 3D picture has its own view (`environment.view`): the Compatibility renderer writes sRGB codes that end at 1, but the tone curve of the old game needs the light above 1. The view stores 16 bits, `final.gdshader` makes the last step.

## Checks

- `tools/check.sh`: 2444 checks in Godot and 28 tests of the workers, all pass.
- `tools/old_lights.mjs` runs the code of the old game with Bun and writes `game/tests/data/night.json`. The tests compare with it: the state of all 1756 lamps at 12 hours of 3 days (no difference), the direction of the sun and the moon at 16 hours (less than 0.3 degrees), 64 cases of a vehicle against a trunk, 27 of a blast.
- Chromium 1280 × 720, RTX 4060, other programs used the computer. The page has no error in its console.
- With real keys (E) in the page: the switch of a room lights its lamp, a curtain closes, the panel opens, a meter takes the power.
- With a local server (protocol 16) and a second player: his switch, panel, curtain and weather come to the page; the switch that the page turned with key E comes to him. The curtain, the meter and the falling tree of the page were not checked on the side of the other player.

Frame times (median of 2 to 3 s, no limit of the display rate). The other programs change them by up to a factor of 2, so they are not exact:

| Place | Before | After |
| --- | --- | --- |
| Yard, noon | 4.2 to 5.0 ms | 8.1 to 12 ms (one run under more load: 25 ms) |
| Yard, night | not measured | 11 to 24 ms |
| Flat at night | not measured | 18 to 36 ms |
| Stair hall at night | not measured | 23 to 25 ms |

The time to "site: ready" fell from 96 s to 10 s. A new browser profile then compiles the shaders: one frame of the last run took 11.8 s.

## Screenshots

Left the old game, right this one, from the same place.

The yard at noon:

![](img/2026-12-26-environment/noon.webp)

Rain:

![](img/2026-12-26-environment/rain.webp)

The yard at 21:00:

![](img/2026-12-26-environment/night.webp)

A stair hall at 21:00:

![](img/2026-12-26-environment/stair.webp)

The park:

![](img/2026-12-26-environment/park.webp)

The pond:

![](img/2026-12-26-environment/pond.webp)

A flat at 21:00 with its lamp on, the new game only:

![](img/2026-12-26-environment/flat.webp)

## Known limits

- **The first visit stops the picture once.** After the load `warm_up` compiles the shaders. With an empty cache of the browser this took 11.8 s in one frame. The cause inside this frame is not found.
- **Slow in the houses at night**: 18 to 36 ms for a frame in a flat. It is the number of draw calls, not the pixels: half of the resolution changes nothing. The own body moves in each frame, so the 6 sides of the shadow of the lamp are drawn again in each frame (34 ms with the module `players`, 22 ms without it).
- The lit flat was not compared with the old game: its picture of the old game has no lamp on. The street lamp of Grīva and a lit room of a house of the territory were not compared after the last change of the light.
- The option `aa` gives the leaves no smoother edges: the Compatibility renderer has no alpha to coverage.
- Guns and vehicles do not call the lamps and the trees yet: the modules `weapons` and `vehicles` do it. The tests play these calls.
