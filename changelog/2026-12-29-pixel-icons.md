# All icons are pixel pictures in the style of the main menu

Date: 2026-12-29. Pull request: [#275](https://github.com/edgarMeinart/Kalkune/pull/275). Issue: [#271](https://github.com/edgarMeinart/Kalkune/issues/271).

## What changes for the player

The icons were flat one-colour shapes. Now they are pixel pictures with colour and light, as on the first page. 40 of the 124 icons move: fire burns, rain falls, a soldier runs. The option "Less motion" stops them.

![All icons](img/2026-12-29-pixel-icons/all.webp)
![The icons that move](img/2026-12-29-pixel-icons/moving.webp)

| Before | Now |
| --- | --- |
| ![](img/2026-12-29-pixel-icons/hud-before.webp) | ![](img/2026-12-29-pixel-icons/hud-after.webp) |
| ![](img/2026-12-29-pixel-icons/map-before.webp) | ![](img/2026-12-29-pixel-icons/map-after.webp) |
| ![](img/2026-12-29-pixel-icons/controls-before.webp) | ![](img/2026-12-29-pixel-icons/controls-after.webp) |
| ![](img/2026-12-29-pixel-icons/settings-before.webp) | ![](img/2026-12-29-pixel-icons/settings-after.webp) |
| ![](img/2026-12-29-pixel-icons/weather-before.webp) | ![](img/2026-12-29-pixel-icons/weather-after.webp) |
| ![](img/2026-12-29-pixel-icons/shop-before.webp) | ![](img/2026-12-29-pixel-icons/shop-after.webp) |

- **States:** a red edge is "bad", a pale icon is "dim" or "off", a red stroke is "not possible". Below: icons on dark and on white, the plates of the map, the signs of the sectors, the body with its vest, the vehicles, the wheels.
- **Body:** health fills the figure from below, armor fills the vest.
- **Vehicles:** the car and the BTR from above. A bright seat is taken, a red edge is your seat.
- **Commanders of the horde:** four faces that talk, in place of four symbols.
- **Magazine:** cartridges in place of outlines.

![States, plates, signs, body, vehicles](img/2026-12-29-pixel-icons/states.webp)

## How it works

- `tools/icons.py` cuts the sheets of the generator to real pixels (48 × 48 for an icon), gives all icons one palette of 48 colours and writes `game/hud/art/icons.webp` (149 kB) and `icons.json`.
- `Glyphs.icon` makes an icon that moves by itself. Small signs on coloured plates have a simple version of 24 × 24 in one colour (`ink.*`).
- The outline of each sector state is a picture now. Its colour still comes from the palette of the options.
- Pointers that turn stay free to turn: 16 directions would show a wrong angle.
- `game/hud/glyphs.json` and the icon `lock`, which nothing used, are gone.

## Where the pictures come from

Codex made 12 sheets with its image generator on 2026-12-29 (model gpt-6.2-sol, low effort, the login of the owner). The sheets and the prompts are in `sheets/` on the branch [`issue-assets/icon-art`](https://github.com/edgarMeinart/Kalkune/tree/issue-assets/icon-art). The generator refused a sheet with explosives, so the grenades F-1 and RGD-5 and the C4 are renders of the models of the game. Credits names the icons among the pictures made with AI.

## Checks

- New tests: each frame is whole, has no half transparent pixel, and all icons together have at most 48 colours; an icon moves, rests after its last frame, and stands still with "Less motion".
- 16 suites that touch icons passed on the desktop. The check on GitHub runs all.
- The web build on a private server at 1920 × 1080 and 1280 × 720: HUD, map, Controls, Settings, weather, shop, pause. No script error.
- Time of a frame at 1280 × 720 with the HUD and without it, twice for each version: the HUD costs 0.2 and 0.8 ms before, 0.0 and 0.4 ms now. Other work ran on the computer at the same time, so this shows only that the HUD did not get slower by much.

## Known limits

- The body does not breathe: the issue proposed it.
- Panels of a vehicle, the build wheel and the seat wheel were looked at in a scene of their own and not in a drive.
- Nobody looked at the icons on a phone or a Mac.
