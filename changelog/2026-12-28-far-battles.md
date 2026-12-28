# Battles far away

Date: 2026-12-28. Pull request: not open yet. Issue: [#155](https://github.com/edgarMeinart/Kalkune/issues/155), the page part for milestone M1, part of [#92](https://github.com/edgarMeinart/Kalkune/issues/92).

## What changes for the player

You see and hear a fight for a sector from up to 2 km away. All of it comes from the numbers of the fight on the server.

- **At night:** muzzle flashes, red tracers that glance from the ground, and a glow over the place. Houses hide the tracers, and the glow stands over the roofs.
- **By day:** a column of smoke after one minute of fight, and pale sparks.
- **Sound:** shots, grenades, the horde, howls and shouts. The sound comes later than the light: 3 s at 1 km. At most 8 far sounds play at one time.
- **From 600 m:** small dark figures. When you come within 250 m, the zombies of the real fight stand where the figures stood.
- **Rain and fog:** the light does not come so far. In fog only a weak glow stays at 300 m.
- **The map** shows the result of a fight only when its last step is over. Before, it knew it up to 20 s too early.
- Shots and blasts of other players and of people who call for help have the same light from far away. From 250 m on their shots are louder than before.
- People who call for help shoot until somebody comes. You hear them from 110 to 1300 m. Each one fires 3 rounds in 8 s.

Nothing of this shows until the server sends the war for the sectors.

## How it works

- `game/battles/far_battle.gd` makes a list of events from the numbers and the seed of a step. Each page has the same list. The clock of the server drives it.
- A late page starts in the middle of the step. A hidden tab makes no events and goes on with the present. After a lost link the last step plays to its end.
- `sparks.gd` draws all light in one call, `figures.gd` all figures in one call. The smoke uses the particles that the game has.
- The camera sees 1200 m. Light from farther is drawn at 1100 m, smaller, in the same direction. `relief.gd` knows which hill or house hides it.
- The feet of a figure stand where the server has them. The page gives each one its own height, step, lean and tone.
- `battle_news.gd` keeps the row of a sector until its fight is over.
- `tools/figures.mjs` draws the picture of the figures (32 kB) from the models of the zombies.
- In `game/folk/folk.gd` the random far fight of a survivor is gone. Before the fight the clock of the server drives his shots, so all pages hear the same. The server does not know of these shots.

## Checks

The page ran with `feat/assault-page` (protocol 18) and the server `m1` at dcaf036.

| Check | Result |
| --- | --- |
| The 200 cases of `battle.json` | all within 3 mm of the places of the server |
| 1000 random steps | the rounds, the falls and the grenades are those of the step |
| Two pages, one with a link of 121 ms | the same list in 204 of 204 looks. The clocks differ by 5.5 ms (median) and 16 ms (95 %) |
| A page that joins 2.5 s after the start of a step | it starts at event 40 of the step |
| A walk to a fight, the change at 247 m | 20 figures become 20 zombies. The longest way of a figure between two looks is 0.72 m in 144 ms, and 0.46 m in 76 ms in a later walk |
| The first sound of a shot at 1029 m | 3.0 s after its light (test of `audio.js`) |

Frame time with three battles against none, by turns on one page, 300 m from the nearest battle. Linux computer, 1920 × 1080, 30 turns in each run. Other programs ran at the same time.

| Run | Night: none, three battles | Difference in a pair | Day: none, three battles | Difference in a pair |
| --- | --- | --- | --- | --- |
| 1 | 14.1 ms, 14.2 ms | 0.1 ms | 15.8 ms, 16.3 ms | 0.2 ms |
| 2 | 15.1 ms, 14.7 ms | 0.1 ms | 9.9 ms, 10.3 ms | 0.5 ms |
| 3 | 10.6 ms, 11.0 ms | 0.5 ms | 19.5 ms, 20.5 ms | 0.5 ms |

The script of the module needs 0.15 to 0.17 ms for a frame in the browser. The limit of the issue is 0.35 ms on a Mac, and nobody measured it there. Light and figures are 2 draw calls and at most 640 triangles.

The level at the ears, 1000 m away, by day: −33.6 dB on the side of the battle, and −39.0 dB without it.

## Known limits

- Turrets, wrecks and bodies of defenders are not there. They come with #137, #140, #144 and #95.
- There are no new sound recordings. The howls and screams are those of the game.
- At 1500 m near a shore the wind and the water are louder than the battle.
- No person tested yet if he finds the direction by eye and by ear.
- The frame time on a Mac is not measured.
- Trees do not count as cover for the sound and for light from more than 1100 m.
- A battle within 250 m that stays numbers has no light and no sound of its own.

## Pictures

A script put the player at these places. The server ran real fights. The night has no moon.

300 m, at night, by day, and in fog:

![300 m at night](img/2026-12-28-far-battles/night-300.webp)

![300 m by day](img/2026-12-28-far-battles/day-300.webp)

![300 m in fog](img/2026-12-28-far-battles/fog-300.webp)

600 m, at night, by day, and in rain:

![600 m at night](img/2026-12-28-far-battles/night-600.webp)

![600 m by day](img/2026-12-28-far-battles/day-600.webp)

![600 m in rain](img/2026-12-28-far-battles/rain-600.webp)

800 m and 1000 m:

![800 m at night](img/2026-12-28-far-battles/night-800.webp)

![800 m by day](img/2026-12-28-far-battles/day-800.webp)

![1000 m at night](img/2026-12-28-far-battles/night-1000.webp)

![1000 m by day](img/2026-12-28-far-battles/day-1000.webp)

1500 m and 1900 m:

![1500 m at night](img/2026-12-28-far-battles/night-1500.webp)

![1500 m by day](img/2026-12-28-far-battles/day-1500.webp)

![1900 m at night](img/2026-12-28-far-battles/night-1900.webp)

![1900 m by day](img/2026-12-28-far-battles/day-1900.webp)

The houses hide this fight at house 16, 900 m away: the glow shows, the flashes do not.

![Behind houses](img/2026-12-28-far-battles/night-900h.webp)

The figures of a real fight, held still, with the eye 45 m away for this picture:

![The crowd](img/2026-12-28-far-battles/crowd.webp)
