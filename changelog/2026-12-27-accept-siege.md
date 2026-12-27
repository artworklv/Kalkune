# Acceptance of the play, part 2: the siege and the horde

Date: 2026-12-27. Pull request: [#24](https://github.com/edgarMeinart/Kalkune/pull/24)

## What changes for the player

Nothing new here. The fault that this part found (two texts across each other after a lost siege) is described in [the clock](2026-12-27-clock.md).

## How it was played

Web build in Chromium without a window, 1280 × 720, a private local server of protocol 17 (ef0a6fe). The start is the button of the pause page, a siege that begins at a later wave gets its command. The trigger is the real mouse button; the view goes to the next zombie by a command of the page. The server was changed for the tests: the health of the zombies × 0.05 to 0.35, of the bosses × 0.12 to 0.25, more lives, short breaks between the waves (`K16_SIEGE_FAST`), a start at a later wave (`K16_SIEGE_WAVE`), and the missing entry `reactions.folk`. So this proves the course of the siege, not how hard it is.

| What | Result |
| --- | --- |
| Waves 1 to 6 in one run, 9 and 10 in another | Each wave ends when its last zombie is down; the break counts down with two arrows to the next sides |
| Waves 7 and 8 | Wave 8 began and was lost on purpose; wave 7 began at the end of the first run |
| The Brute (waves 3 and 10) | Bar with his name, walks through a wall of a house and leaves a hole of 1.3 m each time, 2 holes in each of three runs, two of them in house 16; he killed the player once |
| The Siren (waves 6 and 10) | Bar, her scream: the hearing goes down (0.54 one moment later), red and shaking view |
| The Glutton (wave 9) | Bar, spits: the drop flies, a pool of acid stays; 53 zombies became 66, because small ones come out of him |
| Money | +25 for a zombie, +50 for a head, +500 for the Brute, 1500 for the won siege |
| Win | "You held out", a crate, the number of the killed, the line of a neighbour and the newspaper |
| Loss | The lives go 2, 1, 0; after the repair the title stands alone; "They took the place", wave 8 of 10, the newspaper |
| A horde without a command | `K16_PRESSURE_FAST` only shortens the wait: "They are coming" at the place where the player stands, 4 waves with 13, 18, 23 zombies and more, 5 lives. The first two were beaten and the third began, then the time of the run was over |

![The siege](img/2026-12-27-accept-siege/siege.webp)

## Limits

- Not one run from wave 1 to wave 10, and not with the real health of the zombies.
- The server ef0a6fe stops when a saved helper dies: `data/plans.json` has no `reactions.folk`. The test server has this entry; the real one needs it.
