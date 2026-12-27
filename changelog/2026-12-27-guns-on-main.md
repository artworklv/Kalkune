# The guns with the lamps, the cars, the zombies and a second player

Date: 2026-12-27. Pull request: [19](https://github.com/edgarMeinart/Kalkune/pull/19)

## What changes

- The own arms and guns are no longer almost black in a lit room. They look as in the old game from the same place.
- No thumb stands in the picture of the SVD sight.
- The picture in a magnifying sight keeps its bright parts. The night sight works by day.
- Bullets fell fences, wickets and trees also without a server. A gate or a wicket takes damage from bullets.
- A player who changes his guns in the inventory and stands still has the new gun in the hands for the others. Before, they saw empty hands until his next step.
- The first scorch mark, crater, rocket and C4 stop the game less.

## Cause

- **Dark guns, 1.** `wx_part` is the part of the mirror of the sky that a surface shows. Its value without a setting was 0.35, the value of the finishes in a room. The guns, the arms, the marks, the zombies, the vehicles and the earth of a crater never set it. The old game has 1 for them. Now 1 is the value without a setting; the finishes and the curtains set 0.35.
- **Dark guns, 2.** The 3 nearest lamps are real lights with shadows. The body that makes the shadow of the own player stands where the camera is, so its hands and its gun put the rear half of the visible gun in the shadow. Now the shader gives all lamp light to the own hands (`OWN_HANDS` in `lamplight.gdshaderinc`), and the own body is a column below the eye that shades them when the lamp is behind the player.
- **Thumb.** The camera of the sight leaves out the layer of the own gun, but the arms were not on that layer.
- **Sights.** The picture of the sight had no values above 1, and the environment multiplies the light by 8. All light above 1/8 was white.
- **Wear.** `LocalRules` did not read `th` and `tr` of the event `land`. A gate has its own collision layer, and the shot did not ask for the thing there.
- **Kit.** The pose with the new gun went to the server before the event `kit`. The server then has no gun for the player, and an equal pose is not sent again. The old game has the same fault.
- **First effects.** A material without a lamp near is another shader program than with one. The warm-up at the start made only the program with a lamp. The marks were also removed after 0.3 s, before the view drew them.

## Files

`game/weapons/`: `weapons.gd`, `first_person.gd`, `scope.gd`, `lens.gdshader`, `gun.gdshaderinc`, `trace.gd`, `local_rules.gd`. `game/fx/marks.gd`. `game/tests/test_weapons.gd`.

Files of other modules: `game/world/weather.gdshaderinc` and `lamplight.gdshaderinc`, `game/lamps/lamps.gd` (a column with the whole light of a lamp) and `curtains.gd`, `game/players/actor.gdshaderinc` and `players.gd` (the sound of a hit), `game/core/shaders.gd` (`places`, and `settle` has no time limit when it is not `calm`), `game/destruction/destruction.gd` (the warm-up).

## Checks

Chromium, 1280 × 720, RTX 4060; other programs used the computer. The only error in the console was `audio: no sound flesh`: the call had the wrong name. It is corrected after these runs, so the sound of a bullet in a body was not heard in the web build.

- 14 guns in a flat at 12:00 and at 21:00: from the hip, in the sights, a shot, the reload. The RPG-7 from the hip and in the sights, C4 in the hand. The old game from the same place for 13 of them.
- The 7 sights at 12:00 and at 23:00, beside the old game. By day the ring round the lens of the night sight is dark grey in both games: it is the eyecup.
- A bullet breaks the lamp of a flat, a chandelier and a pane of a detailed house, and a pane of house 16.
- 14 short bursts of the RPK-74M: a trunk of 11 cm leans, then falls. A picket wicket falls.
- Two pages on a local server (protocol 16): shots and hits both ways, the reload, the kit, the rocket, C4 that explodes and C4 that the other one defuses, a grenade, the vest from the floor (+50).
- A Moskvich on the server: a bullet through the car breaks 2 panes, 2 shots flatten 2 tyres, then the body has 0 hp, the car burns and explodes.
- Zombies on the server: an arm 100 → 90, the body 80 → 63, the head 63 → 12 → dead. A grenade in a group: 23 zombies left before it, 10 after it. The shot at the leg missed.
- Blood of a player on the wall behind him.
- Tests: weapons 1000, fx 21, destruction 102, players 92, lamps 178, all pass. New: bullets wear a fence and a tree without a server.

The longest frame at the first use, with an empty shader cache:

| First … | Before | After |
| --- | --- | --- |
| shot | 26 ms | 24 ms |
| shot of each other gun | 14 to 26 ms | 15 to 22 ms |
| pane of house 16 | 17 ms | not measured again |
| rocket | 52 to 171 ms | 60 ms |
| C4 | 189 ms | 16 ms |
| hand grenade | 163 ms | 68 ms |
| scorch mark | 165 ms | 12 ms |
| crater | 181 to 226 ms | 14 ms |

"Before" is main with only the first cause and the sights corrected. The grenade was measured before the last change of the warm-up.

Yard at noon with a gun, median: 10.5 ms before, 7.7 to 10.9 ms after. The difference is smaller than the noise of the machine.

## Pictures

The AK-74M under the lamp. Left the old game, right this game. Above: before the change of the shadow, below: after it.

![](img/2026-12-27-guns-on-main/lamp.webp)

The guns at 21:00 and at 12:00:

![](img/2026-12-27-guns-on-main/night.webp)

![](img/2026-12-27-guns-on-main/noon.webp)

In the sights, a shot, the reload:

![](img/2026-12-27-guns-on-main/use.webp)

The sight of the SVD: the old game, before, after:

![](img/2026-12-27-guns-on-main/thumb.webp)

The night sight at noon and at 23:00, left the old game (its yard has no crater), right this game; then the other sights:

![](img/2026-12-27-guns-on-main/nspu.webp)

![](img/2026-12-27-guns-on-main/sights.webp)

A lamp of a flat and a chandelier of a detailed house, before and after the bullet:

![](img/2026-12-27-guns-on-main/lamps.webp)

A pane of a detailed house:

![](img/2026-12-27-guns-on-main/pane.webp)

A tree and a wicket under fire:

![](img/2026-12-27-guns-on-main/wear.webp)

Blood on the wall, a tyre, the fire and the explosion of a car:

![](img/2026-12-27-guns-on-main/fire.webp)

Two players: the charge, defused, the reload, the new gun of the kit, the vest, a hit:

![](img/2026-12-27-guns-on-main/two.webp)

A grenade in a group of zombies:

![](img/2026-12-27-guns-on-main/group.webp)

## Known limits

- In the streets, frames of 400 to 540 ms come while tiles load for the first time: shader programs of the territory with a lamp near.
- A hole in a picket fence can hang in the gap between two slats: the panel is one box for a bullet.
- Not looked at: bullets at a lamp post and at a sign; a hit on the leg of a zombie; the wear of a fence with two players.
