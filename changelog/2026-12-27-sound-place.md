# The metal echo is gone

2026-12-27. Part of [#40](https://github.com/edgarMeinart/Kalkune/issues/40). Pull request: [#69](https://github.com/edgarMeinart/Kalkune/pull/69).

A player reported that all sounds are as in a metal room, also outside. The report was correct.

## What changes for the player

- A street sounds as a street, and a flat sounds as a flat. The echo is the echo of the three.js game.
- The player hears if a near sound is in front, behind, above or below. Before, the game knew only left and right.
- A sound does not stop or crackle when a frame is late.
- The neighbours behind a door and behind an evening window are not too quiet any more.

## Cause

The three.js game calculates echo data for two places: a room and the yard. The browser combines each sound with this data. The result is a smooth tail without a tone.

The port played all sounds in the mixer of Godot. That mixer has no such function. The port used the built-in reverb of Godot and two constant delays. Three faults followed:

1. The echo was much too loud. 0.3 s after an own shot in the yard, the echo was 11 dB below the direct sound. In the three.js game it is 27 dB below.
2. The echo repeated itself each 45 ms to 56 ms. The ear hears such a repetition as metal.
3. The echo of a far or hidden sound had all its high tones. In the three.js game the air and the walls remove them first.

The game found the correct place. It asked at 6000 points if the point is in a house. The answer differs from the three.js game at 1 point.

## Solution

`web/src/audio.js` is new. It is the sound graph of the three.js game with the same nodes, the same echo data and the same numbers. `game/audio/audio.gd` tells it which sound plays, and where. The mixer of Godot plays nothing any more.

```mermaid
flowchart LR
  G["Game: which sound, where"] --> A["Air and walls"]
  A --> P["Direction (HRTF)"]
  A --> S["Echo of the place"]
  P --> H["Hearing"]
  S --> H
  H --> L["Limiter"]
  L --> O["Loudspeaker"]
```

The comparison of the two games also found these differences. This change removes them:

| Part | Before | Now, as in the three.js game |
| --- | --- | --- |
| Direction | Left and right | HRTF nearer than 40 m |
| Limiter | Hard limit at -0.5 dB | Compressor from -6 dB, ratio 12 |
| Change of the place | At once | 0.25 s |
| Moving loops | Only a new pitch | A delay of the distance / 343 m/s, which gives the pitch |
| Neighbours, evening windows | The wall counted two times | One time |
| Number of sounds | 72 players at most, a new sound was lost | No limit |
| Eye in a car below the water, head dry | Sound as under water | Sound as in air |
| Another player jumps through a window | No sound, an error in the log | Glass breaks |
| A torn garage gate hits the ground | No sound | Metal |
| Falling trees, a car that falls into water | Normal pitch | The pitch depends on the size |
| Shards of a pane | At once (guns, vehicles) | 0.25 s after the break |

## Measurements

`tools/hear.mjs` starts both games in a browser and records their output. It plays the same sounds at the same places. A short click gives the exact echo of a place.

The old game and this build agree at six places: the yard, a street, the park, a stair hall, a flat and the basement. The browser was Chrome on macOS with 48 kHz.

| Value | Largest difference | Limit |
| --- | --- | --- |
| Time for 60 dB, 250 Hz to 4 kHz | 0.1 % | 15 % |
| Echo against the direct sound | 0.5 dB | 2 dB |
| Lines in the tail (diffuse noise: 7.7 to 8.0) | 0.0 dB | no lines |
| Level of a shot, a step, a door, a voice, an engine | 0.6 dB | none |

The own shot in the yard and on a street of Grīva. The levels are those of the echo against the direct sound:

| Place, build | 0.1 s | 0.3 s | 0.5 s | 1.0 s | Strongest repetition |
| --- | --- | --- | --- | --- | --- |
| Yard, three.js | -19 dB | -27 dB | -35 dB | -53 dB | 0.13 |
| Yard, before | -14 dB | -11 dB | -12 dB | -25 dB | 0.22 at 55.6 ms |
| Yard, now | -19 dB | -27 dB | -35 dB | -53 dB | 0.12 |
| Street, three.js | -19 dB | -27 dB | -36 dB | -53 dB | 0.14 |
| Street, before | -13 dB | -11 dB | -13 dB | -32 dB | 0.41 at 44.9 ms |
| Street, now | -19 dB | -28 dB | -35 dB | -53 dB | 0.17 |

The same shot in a house:

| Place, build | 0.1 s | 0.3 s | 0.5 s | Time for 60 dB at 1 kHz |
| --- | --- | --- | --- | --- |
| Stair hall, three.js | -16 dB | -31 dB | -48 dB | 0.64 s |
| Stair hall, before | -13 dB | -11 dB | -14 dB | 1.27 s |
| Stair hall, now | -17 dB | -31 dB | -47 dB | 0.67 s |
| Flat, three.js | -16 dB | -31 dB | -48 dB | 0.73 s |
| Flat, before | -9 dB | -13 dB | -15 dB | 0.99 s |
| Flat, now | -16 dB | -31 dB | -48 dB | 0.73 s |

With the ears under water, a shot 40 m away was 12 dB too quiet and a voice was 7 dB too quiet. Now the difference is 0.7 dB or less.

The sounds of a place without an event are wind, trees, birds, roads and the shore. `tools/hear.mjs --ambience` recorded them for 20 s. The level of the left ear:

| Place | three.js | Before | Now |
| --- | --- | --- | --- |
| Yard, noon | -26.6 dB | -27.0 dB | -26.5 dB |
| Yard, night | -35.7 dB | -36.4 dB | -35.6 dB |
| Park, noon | -24.8 dB | -25.3 dB | -24.7 dB |
| Pond, noon | -29.1 dB | -27.4 dB | -29.2 dB |
| Street in Grīva, noon | -41.5 dB | -38.0 dB | -42.0 dB |

In a stair hall the neighbours talk at random moments, so 20 s give no level to compare. The level between their words is -43 dB in both games.

## Listen

Each file has the same five sounds: an own shot of the AK, a shot 40 m away, a step, a door, a voice. Nobody in the team can hear them, so a person must listen. The files are MP3, because a Mac opens them without a program.

| Place | three.js game | Before | Now |
| --- | --- | --- | --- |
| Yard | [old](audio/2026-12-27-sound-place/yard-old.mp3) | [before](audio/2026-12-27-sound-place/yard-before.mp3) | [now](audio/2026-12-27-sound-place/yard-now.mp3) |
| Street in Grīva | [old](audio/2026-12-27-sound-place/street-old.mp3) | [before](audio/2026-12-27-sound-place/street-before.mp3) | [now](audio/2026-12-27-sound-place/street-now.mp3) |
| Stair hall | [old](audio/2026-12-27-sound-place/hall-old.mp3) | [before](audio/2026-12-27-sound-place/hall-before.mp3) | [now](audio/2026-12-27-sound-place/hall-now.mp3) |
| Flat | [old](audio/2026-12-27-sound-place/flat-old.mp3) | [before](audio/2026-12-27-sound-place/flat-before.mp3) | [now](audio/2026-12-27-sound-place/flat-now.mp3) |

No screenshots: the change is not visible.

## Limits

- The echo knows two places, a room and the yard. A field has the echo of the yard, as in the three.js game.
- The Godot editor and the tests make no sound, because there is no page.
- The game looks for a wall between a moving loop and the ears five times in a second. The three.js game tests it only at the start of the loop.

## Files and checks

- Files: `web/src/audio.js`, `game/audio/audio.gd`, `game/audio/voice.gd`, `game/audio/ambience.gd`, `tools/hear.mjs`, `tools/echo.mjs`.
- `web/test/audio.test.mjs` measures the echo data: the decay, and no tone in the tail.
- These tests pass: interface (223), weapons (1000), vehicles (178), plants (119), destruction (103), garages (18), players (110).
