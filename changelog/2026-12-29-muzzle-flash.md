# The flash of a shot is fire, not squares

Date: 2026-12-29. Issue [187](https://github.com/edgarMeinart/Kalkune/issues/187).

## What changes for the player

- No square shows at a gun any more, by day, at night and in fog.
- The muzzle gives the form of the flash: a plain barrel, a slotted flash hider, the brake of the AK-74M, the short barrel of the AKS-74U, a compensator.
- No two shots are alike. By day most shots show only a small core. At night some shots have a second, larger flame.
- Unburnt powder flies as sparks, thin gas stays in the air, and the barrel smokes after a long burst. A suppressor shows only gas.
- Other players, the survivors and the guns of the BTR have the same flash.

## The cause

The shader of the own flash added its light to the picture, and the fog of the engine worked on it too. The fog does not know which part of a square is empty, so it gave its colour to the whole square. The flash of the others had no fog, but its picture began with a hard white block.

## How it works

- `game/fx/muzzle_flash.gdshader` computes the jets of gas in one square that faces the camera. `game/fx/muzzle_flash.gd` has the forms. One shader replaces one shader, and the own flash is one draw call in place of three.
- `keep_flames()` in `game/environment/final.gdshader`: the tone curve made each flame pale. Light of nearly one pure colour keeps a part of its colour now.
- `gas()` and `wisp()` in `game/fx/fx.gd` are the sparks and the smoke.

## Sources

- Pistols: [Makarov](https://commons.wikimedia.org/wiki/File:Makarov_PM-2.jpg), [Glock 17](https://commons.wikimedia.org/wiki/File:Glock_17_(9mm)_Muzzle_Flash.jpg), [9 mm at 3000 frames for each second](https://vimeo.com/675986873)
- AK-74M by day: [photo 1](https://commons.wikimedia.org/wiki/File:ReconCompany4thOTBr07.jpg), [photo 2](https://commons.wikimedia.org/wiki/File:Internal_Troops_of_the_Ministry_for_Internal_Affairs_(Russia)_(494-28).jpg), [slow motion](https://blog.roninsgrips.com/very-cool-slow-motion-video-of-ak-74-operating---see-it-from-many-angles)
- 7.62 mm and muzzle devices: [AK-47 at night with sparks](https://commons.wikimedia.org/wiki/File:Night-fire-sustainment-training-Helmand-province-ftd-720x540.jpg), [a comparison in the dark](https://www.thefirearmblog.com/blog/2016/11/01/ak-muzzle-flash-dark)
- Machine guns: [M240B at night](https://commons.wikimedia.org/wiki/File:210305-M-KO875-1294C.jpg), [M240B by day](https://commons.wikimedia.org/wiki/File:3-2_Soldiers_conduct_an_assault_course_during_NATO_BG-P_(6188764).jpg)

## Checks

- `tools/effects.mjs --flashes` fires in fog and measures the light: 0.08 to 0.20 % of the picture. With the fault built in again it is 3.8 to 25.7 %, and the tool fails.
- `game/tests/test_fx.gd`: day and night, the short barrel, the suppressor, the end of a flash.
- Frame time at 1280 × 720 at night, on our Linux computer. A flash in each frame, switched on and off 8 times: 7.8 ms with it and 7.9 ms without it, the median of the differences is 0.1 ms. In 12 bursts of the AK-74M a frame takes 1.25 ms more than at rest, before the change and after it.
- The web build in Chromium with the real number keys and the real mouse button: the two night pictures below.

## Limits

- The frame times come from a computer with other work on it. The run of 12 bursts resolves about 0.7 ms, and not the 0.3 ms of the issue. The test with a flash in each frame is the finer one.
- The gas of a suppressor is thin, and nearly invisible at night.
- The game has no shotgun, so there is no flash for one.

## Pictures

Real photos on the left, the game on the right: a Makarov, a Glock 17 beside the Desert Eagle, the AK-74M by day, an M240B beside the PKP:

![Photos beside the game](img/2026-12-29-muzzle-flash/beside-photos.webp)

The photos are from Wikimedia Commons: SteveStrumm and Jonathanmallard (CC BY-SA 3.0), Clinton & Charles Robertson (CC BY 2.0), Vitaly V. Kuzmin (CC BY-SA 4.0), Cpl. Elijah Abernathy (public domain). They are cut. The jets of the released version are a little straighter and hotter.

The SVD by day, before and now:

![Before: translucent squares](img/2026-12-29-muzzle-flash/before-day.webp)
![Now: jets of the slots](img/2026-12-29-muzzle-flash/after-day.webp)

A pistol and the AK-74M at night, and an SVD from the side:

![Pistol](img/2026-12-29-muzzle-flash/night-pistol.webp)
![AK-74M](img/2026-12-29-muzzle-flash/night-rifle.webp)
![SVD from the side](img/2026-12-29-muzzle-flash/night-other.webp)
