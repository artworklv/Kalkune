# The dead climb over a wall or tear it down

Date: 2026-12-29. Pull request: not open yet. Issue: [#130](https://github.com/edgarMeinart/Kalkune/issues/130), a part of [#94](https://github.com/edgarMeinart/Kalkune/issues/94).

## What changes for the player

A closed ring of sandbags is no safe place any more. The dead take the open way when it is short. When it is long, they come over the wall or through it.

![A walker pulls himself over the wall](img/2026-12-29-dead-at-walls/climb.webp)

- **Climb.** A walker, a maimed one and the screamer put their arms on the top row and pull themselves over. This takes 2.4 s, and they cannot strike in this time. Each second hit throws them back.
- **Leap.** A runner and a lurker are over the wall in 1 s, also over the wall with a loophole.
- **Tear.** A fat one, a siren and a glutton beat on the sacks. So do all who crawl or have no arms. Sand jumps out, and the wall loses health. At most three beat on one piece, and the others look for a place beside it.
- **Charge.** A brute does not stop at a wall. His charge ends each piece in its way.
- **A gap works.** The dead go through a gap that you leave. They also like a worn piece more than a new one, so you can choose the place of the fight.

![A pack at a line of walls](img/2026-12-29-dead-at-walls/pack.webp)

## How it works

- The worker of the ways knows each wall as a line with a price in metres. The price is 1 m to 6 m by its health, and less for a low wall. A step over it is a link in the field. A blow changes only the price, so the places near the wall stay.
- The page that moves a zombie decides about climb and blow. It sends `zwall` for each blow, and the server computes the damage.
- The climb is mode 8 and the blows are mode 4, as before. Another page finds the wall below the zombie and shows the same clip.
- There are three new clips for each body: `WallClimb`, `WallVault` and `WallTear`. They need no new pipeline.

## Measurements

One zombie outside a closed ring of 8 pieces, one player in it. The time runs from the touch of the wall until the zombie can strike him.

| Kind | Before | Now |
| --- | --- | --- |
| Walker, maimed, screamer | a jump after 2.5 to 3.3 s on the spot | 2.8 to 3.1 s, climbs |
| Runner, lurker | the same jump | 0.9 s, leaps |
| Brute | the charge stopped, then the jump | 0.4 s, breaks through |
| Fat | the same jump | 18 s, 8 blows |
| Crawler | never | 35 s, 24 blows |

Fourteen zombies of four kinds at a line of 11 pieces for 25 s: none stood still for 4 s.

We played an assault of full size for 200 s on a private server of milestone 2. In it 8 zombies went over the walls and 2 beat on them. The server took 144 health from the walls in 8 messages.

## Differences from the issue

- A zombie that hunts a survivor has no second field of ways. It goes straight on, and a wall in its line counts as the next step.
- The clips have the names `WallClimb` and `WallVault`, not `ClimbOver`.
- The blows use the sounds that the game has, not new takes.
- A zombie stops to beat at a stump of 0.38 m, because it can step over it. So a wall needs fewer blows than its whole health.

## Checks

- `game/tests/test_dead_at_walls.gd`: each kind at a closed ring, hits and a lost leg in the climb, a crowd, the view of another page.
- `web/test/ways.test.mjs`: the way round a wall of 4 m and over a long one. The weak piece of a ring and a gap draw the way. The ways without walls are the same as before.
- `tools/squads.mjs --dead` makes the pictures. We looked at each of them.
- We did not measure on a Mac, and no two real players looked at the same climb.
