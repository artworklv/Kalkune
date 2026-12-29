# Soft smoke, marks beside the HUD, a gun that you see at night

Date: 2026-12-29. Issues [187](https://github.com/edgarMeinart/Kalkune/issues/187) and [188](https://github.com/edgarMeinart/Kalkune/issues/188).

## What changes for the player

- The smoke of a hand flare is one soft column that leans in the wind. The flame lights it from below. No single puff has an edge.
- The mark of a goal does not lie on the health, the ammunition, the grenades, the minimap or a card any more. It moves the shortest way out. Two marks at the edge stand side by side.
- The gun on the page of the loadout has lamps of its own, and it is as bright at night as by day. The night outside is as dark as before.

## How it works

- Smoke: the pictures of a puff in `volumes.png` are opaque inside and have a clear edge. The flare uses veils now (`VEIL` in `game/fx/particles.gdshaderinc`), which fade out to zero and have moving wisps.
- Marks: `game/hud/mark_place.gd` finds the place, and `areas()` in `game/hud/hud.gd` lists the parts of the HUD. The marks of the missions and those of the sectors use both.
- Loadout: the uniform `studio` in `game/weapons/gun.gdshaderinc` replaces the light of the world with three lamps in the axes of the view. Only the gun of this page has it.

There is no new shader file and no new render mode.

## Checks

- Tests: 72 directions round the player at 1280 × 720, 1920 × 1080 and 3440 × 1440, each in 3 languages, and no mark covers the HUD. The gun of the loadout has the lamps, the gun in the hands does not.
- The web build, with the pictures below. For the marks a script put four goals round the player, on a private server.
- The smoke of 3 flares 6 m away costs 0.2 ms, before 0.1 ms, at 1280 × 720 on our Linux computer.
- `tools/pipelines.mjs` with a graphics card: at most 94 pipelines in a view, at Home at 12 h. The limit is 94.

## Limits

- A mark of a sector and a mark of a mission can still cover each other.

## Pictures

The smoke on the live page before, and now from 3, 17 and 60 m at night and from 3 m by day:

![Before](img/2026-12-29-night-look/smoke-before.webp)
![3 m](img/2026-12-29-night-look/smoke-night-3.webp)
![17 m](img/2026-12-29-night-look/smoke-night-17.webp)
![60 m](img/2026-12-29-night-look/smoke-night-60.webp)
![3 m by day](img/2026-12-29-night-look/smoke-day-3.webp)

The marks before ("753 m" on the ammunition), and now at 1280 × 720 and 2560 × 1080:

![Before](img/2026-12-29-night-look/marks-before.webp)
![1280 × 720](img/2026-12-29-night-look/marks-1280.webp)
![2560 × 1080](img/2026-12-29-night-look/marks-wide.webp)

The loadout at night before, and now at night and by day:

![Before](img/2026-12-29-night-look/loadout-before.webp)
![Night](img/2026-12-29-night-look/loadout-night.webp)
![Day](img/2026-12-29-night-look/loadout-day.webp)
