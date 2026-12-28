# The body and the gun go to the target

Date: 2026-12-29. Issue [189](https://github.com/edgarMeinart/Kalkune/issues/189).

## What changes

- A survivor and another player who aims show the head, the chest and the barrel in the direction of the shot: standing, kneeling, lying, on the way, round a corner, at a sill and out of the window of a car, with each gun.
- A survivor turns to a new target in about 0.2 s, and the turn begins and ends slowly. The server turns him 0.25 s before the first round, so the barrel is there at the first round.
- A round of a survivor that misses goes at most 2.3° aside. Before, a miss at 5 m could go up to 1.3 m aside, far from the barrel.

## Cause

A gun has a clip for the upper body, a stance has a clip for the hips and the legs. The clip of the gun belongs to the hips of a person who stands upright. In the crouch the hips lean 22 to 25° ahead, and the chest, the head and the gun went with them. The bullets are drawn from the muzzle to the target, so they were right. The same fault, smaller or larger, was in each stance whose hips lean or turn. Four more causes:

- A lying player bent his back by only half of his look: 10° too little at the lower limit, 17° at the upper one.
- The turn to the side came after the turn up, so the two together missed: up to 10° in a turn on the spot, more in a run aside.
- The lean round a corner turned the barrel with the chest, up to 36°.
- A survivor aimed from 1.45 m above his feet also when he knelt, and kept the last target until the next round.

## The fix

- `Actor._aim_chest()` gives the spine the turn that brings the chest from the hips of the clip back to upright hips, then the look up, then the look to the side. The hands and the gun turn with the chest as one piece.
- The hips of a crouched person with a gun are 0.10 m lower, so his head stays as high as before (1.06 m), also behind a cover. The feet stay in place.
- A player out of a window of a car turns his hips when he shoots farther back than the spine can turn.
- `Survivor` aims from the line of the barrel at his shoulder. Before the first round he takes the zombie that he looks at.

Files: `game/players/actor.gd`, `game/players/bodies.gd`, `game/players/remote_player.gd`, `game/folk/survivor.gd`, `game/folk/folk.gd`.

## Measurement

The largest angle between the barrel and the look, in a test without a window: all 14 guns that the arms hold for the first three lines, five of them for the others; looks from 57° down to 57° up.

| Stance | Before | After |
| --- | --- | --- |
| Stands | 4.2° | 0.6° |
| Kneels | 27.0° | 0.6° |
| Lies | 28.7° | 0.0° |
| Walks | 20.1° | 3.3° |
| Walks crouched | 26.1° | 2.1° |
| Runs aside | 32.9° | 4.3° |
| Round a corner | 36.4° | 0.6° |
| Round a corner, crouched | 43.4° | 0.6° |
| At a sill | 4.6° | 0.6° |
| In a car, 46° to the side | 33.0° | 0.6° |

A lying player cannot look 57° down or up in the game: in his limits the fault was 10° and 17°.

## Pictures

Before (left) and after (right), from the web build. A survivor kneels and shoots at a zombie 14 m to the left on level ground. The view is that of the picture of the owner:

![](img/2026-12-29-survivor-aim/kneels.webp)

Another player: kneels and looks 29° down, lies and looks 29° up, shoots back out of the window of a car:

![](img/2026-12-29-survivor-aim/players.webp)

## Checks

- `test_players.gd`: 11 stances with each gun, over the time of a step: the barrel below 5° beside the look, the left hand below 2 cm on the gun, the head below 12°.
- `test_folk.gd`: a kneeling and a standing survivor, 12 targets at 5 to 200 m, up and down: 0.25 s after the turn of the server the barrel is below 5° beside the line of the round, and it does not jump.
- With the old code 271 of the 658 checks of these two files fail.

## Known limits

- A survivor who walks after a player gets no turn from the server before his first round. The page takes the nearest zombie for his target, as the server does.
- A lying player who looks 20° down on flat ground has his elbows and the muzzle in the ground.
- The recoil lifts the barrel for a moment; the angles are those at the moment of the shot.
