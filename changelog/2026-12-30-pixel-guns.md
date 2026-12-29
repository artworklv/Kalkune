# The guns are pixel pictures too, and the pale line round the icons is gone

Date: 2026-12-30. Pull request: [#280](https://github.com/edgarMeinart/Kalkune/pull/280). Issue: [#271](https://github.com/edgarMeinart/Kalkune/issues/271). Follows [the pixel icons](2026-12-29-pixel-icons.md).

## What changes for the player

- **Guns:** white silhouettes became pixel pictures in colour: on the HUD, in the list of kills, in the wheel, the inventory (I), the shop and Controls.
- **Inventory and wheel:** the picture shows the modules and the finish of your gun, for example a suppressor or gold.
- **Icons:** the pale line of one pixel round each icon on the HUD is gone. The dark outline stays.
- **HUD:** the row of the carried guns stands above the grenades. Before, it lay over them after a change of the gun.

| Before | Now |
| --- | --- |
| ![](img/2026-12-30-pixel-guns/before.webp) | ![](img/2026-12-30-pixel-guns/hud.webp) |

![All guns](img/2026-12-30-pixel-guns/all.webp)
![Inventory with a gold AK-74M](img/2026-12-30-pixel-guns/inventory.webp)
![Shop](img/2026-12-30-pixel-guns/shop.webp)

## How it works

- The guns are the models of the game, not pictures of a generator: so each module shows at its place. `game/weapons/gun_icons.gd` draws a model in the light of the icons, brings it to 150 × 62 real pixels, gives it the 48 colours of the icons and a dark outline.
- `tools/guns.mjs` takes the plain guns from the game for the atlas of the icons. The file `ui/guns.webp` of the model archive is not loaded any more.
- The old picture had no depth in the browser: an inner part could lie over the outer one. In one white colour nobody saw it. The material writes its own depth now.

## Checks

- New test: whole pixels, colours of the palette, one pixel of outline, a picture for each gun. The suites `interface`, `menu`, `weapons`, `people`, `players`, `turrets`, `guide`, `works`, `front_map` and `squads` passed.
- The web build on a private server at 1920 × 1080: HUD, kills, inventory with and without modules, shop. No script error.

## Known limits

- The HUD, the kills and the shop show the plain gun, without your modules.
- The wheel uses the pictures of the inventory. Nobody opened it for this change.
