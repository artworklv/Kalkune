# Players build walls of sacks

Date: 2026-12-28. Pull request: not open yet. Issue: [#125](https://github.com/edgarMeinart/Kalkune/issues/125), part of [#94](https://github.com/edgarMeinart/Kalkune/issues/94).

## What changes for the player

Press **Y**. A wheel shows four pieces with their price: a wall, a corner, a low wall and a loophole. Select one with the mouse or with 1 to 4. The gun goes down, and an outline lies on the ground where you look. Green means that the wall can stand there. Red shows a short reason, for example "People arrive here".

![The wheel, a green outline, a red outline and an outline at night](img/2026-12-28-build-walls/wheel-outline.webp)

- The mouse wheel turns the outline by 15°. Near the end of another wall it snaps to that end. Shift switches the snap off.
- A click pays and puts a rope with 4 pegs there.
- Hold the use key in front of the rope. Your hands fill the wall, 4 sacks in a second. Other players can help.
- The build mode stays on for the next piece. Y, the right button or a gun key ends it.
- In the build mode, hold the use key for 3 s at your own wall to take it apart. You get half of its price back.

![The site, the hands and the complete wall](img/2026-12-28-build-walls/work.webp)

The walls show only when the server has them. The protocol stays 18.

## How it works

- `game/works/builder.gd` is the build mode. It sends the plan and shows the site only after the answer of the server.
- `game/works/ground.gd` checks the ground: slope, water, things, people, roofs, doors, free ground, limits and money.
- `game/works/work_view.gd` moves the own hands. `game/works/wheel.gd` uses the wheel of the seats.
- The key Y has a slot of its own. A player who has another action on Y keeps it, and the new action gets a free key.

## Differences from the issue

- The hands have no clips from Blender. The arms move to places in the view, as they do for a grenade.
- The sounds are known sounds of cloth, a fall and grass. New files are not necessary.
- To take a piece apart takes 3 s and not 1.5 s, because the server counts 3 s.
- A player sees "Too far" at a site when he is more than 2.9 m away.

## Measurements

Chromium on Linux with an RTX 4060, debug build.

| Item | Target | Result |
| --- | --- | --- |
| Outline and checks in the build mode, mean of a frame | 0.3 ms | 0.10 ms |
| One check of the ground, 10 times in a second | none | 1.3 ms |
| Build mode off | 0 | 0.005 ms |
| Draw calls of the outline | 1 | 1 mesh with 1 surface |
| Render pipelines in a frame at the strongpoint of Home | as few as possible | 1 more for the outline, 0 for a site |
| New sound files | 90 KB | 0 KB |
| From the end of the build mode to the gun | 0.4 s | 0.41 s |
| From the key Y to a complete straight piece, a script with pauses of about 5 s | 10 s for a new player | 11.8 s, and 6.3 s of this for the 24 sacks |

## Checks

- A page with real keys built a wall on a private server and took it apart. A click in the build mode did not shoot.
- The hands go on after a long frame while the key is down. Before this repair, a pause of 1 s ended the work.
- A second player got each change of the sacks at most 80 ms before or after the first page showed it.
- 500 random places near house 16: no permitted place was too near to a door outside or to a place where players come.
- We asked the server about 120 of the permitted places. It refused 7 of them. All 7 are beside the place of a hole of the dead.
- `game/tests/test_works.gd` has a place for each rule, a curve of 7 pieces in both directions, a changed key and the full way of a player.

## Known limits

- Nobody who sees the game for the first time tried it yet. The issue wants three such people.
- The page knows only the middle of the places where the dead dig. So the outline can be green there until the server says "The ground is soft".
- The posts of the defenders are also known only to the server. The outline turns red after its answer.
- The other players do not see special movements of the hands yet (#133).
- To repair a damaged wall is #128.

## Files

`game/works/builder.gd`, `game/works/ground.gd`, `game/works/wheel.gd`, `game/works/work_view.gd`, `game/works/outline.gd`, `game/works/works.gd`, `game/works/heap.gd`, `game/menu/lang/works.json`, `game/menu/binds.gd`, `game/weapons/weapons.gd`, `game/net/net.gd`, `game/tests/test_works.gd`.
