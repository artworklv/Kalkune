# The own dead body, sleeves, fingers and clothes

Date: 2026-12-28. Pull request: [#81](https://github.com/edgarMeinart/Kalkune/pull/81). Part of [#49](https://github.com/edgarMeinart/Kalkune/issues/49), [#51](https://github.com/edgarMeinart/Kalkune/issues/51), [#52](https://github.com/edgarMeinart/Kalkune/issues/52) and [#54](https://github.com/edgarMeinart/Kalkune/issues/54).

## What changes for the player

| Case | Before | Now |
| --- | --- | --- |
| The first 0.3 s after the own death | the camera is in the head of the body and shows the nose, the lips and the sleeves from inside | the camera shows the world. The body shows when the camera is 0.5 m from its head. Its shadow is there all the time. |
| Reload of the PKP and the M249 | at some moments the sleeve closes at the elbow, as the paper of a sweet | the sleeve keeps its thickness |
| Reload of the AS Val | two fingertips come out through the magazine | the fingers lie behind the magazine |
| A pistol in the sights | a black hole at the left shoulder | the inside of the sleeve is plain cloth |
| A person in a skirt, 5 m away | patches of skin come out through the cloth | the cloth is whole |
| Names over the players | thin letters | bold letters with a thick edge |

The three.js game has the faults of the sleeve, the fingers and the shoulder too. The faults of the skirt and of the names were only in the port.

## Causes

- **Death.** The flight of the camera starts at the eye of the dead body. The triangles of the bodies have two visible sides.
- **Elbow.** The clips turn the forearm against the upper arm by up to 180 degrees and turn the hand back by almost the same angle. All vertices at the elbow then meet in one point.
- **Fingers.** The fingers of the clip are bent for a wider magazine.
- **Shoulder.** The sleeve of the arms is open at the shoulder. The camera saw a black strap of the texture from inside, in the light of the ground.
- **Skirt.** The coarser levels of a mesh are made for each mesh alone, so skin and cloth that are some millimetres apart cut through each other. The three.js game removes the covered triangles before it makes these levels, and shows them only from 8 m and 25 m. The port did neither.

## How it works

- `Puppet.share_twist` gives half of the turn to the elbow and half to the wrist. The elbow and the hand stay at their places. It runs for the own arms and for each player who holds a gun. It takes 1.7 µs on the desktop.
- `web/src/covers.js` is the cut of the old game (`lodCore.js`). The worker calls it for each look. A level has a minimum error of 10 mm or 34 mm, so that the engine takes it at about 8 m and 25 m.
- `players.gd` makes the dead body with only a shadow, and `_step_flight` shows it.

## The boxes of the issues

The boxes of #49 and #54 were repaired before, mostly by [#66](https://github.com/edgarMeinart/Kalkune/pull/66), [#68](https://github.com/edgarMeinart/Kalkune/pull/68) and [#69](https://github.com/edgarMeinart/Kalkune/pull/69). Each one was compared with the code of `main` and ticked. The last three boxes:

- **The bodies beside the old game (#51).** All 12 looks stood at the same places in both games. This comparison found the skirt and the names.
- **The bright blue edge of the own gun in shadow (#52).** AK-74M, SVD and AS Val in the shadow of house 16 look the same in both games.
- **The bullet hole in the gap of a picket fence (#52).** This is not a difference: a panel is one box in the three.js game too (`thingMeshes` in `thingKinds.js`).

## Checks

- `test_players.gd` (117 checks). New: the dead body has only a shadow at the start and is visible 1 s later; the forearm turns at most 120 degrees in the reload of the PKP, and the hand stays within 1 mm.
- `body.test.mjs`: skin under cloth is not in the coarser levels, and the strip at the hem stays.
- `test_weapons.gd` (1029) and `test_movement.gd` (28) passed.
- The web build in Chromium on Linux and in Chrome on a Mac, with a private server of protocol 17: reload, aim and shot with real keys, a real death in a siege and the return. The console has no script error.

## Pictures

The moment of the death. Left: the live page. Right: this change, 0.16 s after the death:

![death](img/2026-12-28-bodies-hands/death.webp)

PKP and AS Val at the same moment of the reload. Left: the three.js game (the large face behind the gun is another player at the same place). Right: this change:

![reload](img/2026-12-28-bodies-hands/reload.webp)

The Makarov in the sights. Left: main. Right: this change:

![pistol](img/2026-12-28-bodies-hands/pistol.webp)

The skirt and the name. Left: main. Right: this change:

![skirt](img/2026-12-28-bodies-hands/skirt.webp)

The looks: the three.js game, main, this change:

![bodies](img/2026-12-28-bodies-hands/bodies.webp)

The AK-74M in the shadow. Left: the three.js game. Right: this change:

![edge](img/2026-12-28-bodies-hands/edge.webp)

## Known limits

- The face of a player is still visible from inside when the camera goes into his head, for example when two players stand at one place. The three.js game shows the same.
- A body between 4 m and 8 m has more triangles than before, as in the three.js game. The frame time was not measured.

## Files

`game/players/players.gd`, `game/players/actor.gd`, `game/players/puppet.gd`, `game/players/arms.gd`, `game/players/actor.gdshaderinc`, `web/src/body.js`, `web/src/covers.js`.
