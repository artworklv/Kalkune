# The first evening of a new player

Date: 2026-12-29. Issue: [#262](https://github.com/edgarMeinart/Kalkune/issues/262). It builds on [#102](https://github.com/edgarMeinart/Kalkune/issues/102) and [#225](https://github.com/edgarMeinart/Kalkune/issues/225).

## What changes for the player

| Before | Now |
| --- | --- |
| Five pictures at once, any key closed them | One card with one task. W moves him, and the card stays |
| The goal of the war at the start | The goal of the war after the last step |
| A line counted as read after 2 s | A step ends only when he did the thing |
| Three lines and the cards of the guide in the first minutes | They come after the first evening |

The first card says who he is: "You defend this yard from zombies."

| Step | It ends when |
| --- | --- |
| 1. Walk to the marked position | he is within 1.5 m of the mark 6 m ahead, or walked 8 m |
| 2. Crouch | he crouched for 0.5 s |
| 3. Aim down the approach | the sights were within 12 degrees of it for 0.6 s |
| 4. Shoot until one zombie falls | he killed one, or hurt it less than 8 s before a friend killed it |
| 5. Reload | the gun is loaded. A full magazine counts at once |
| 6. Open the map | the world map is open |
| 7. Click the circled destination | his way point is within 12 m of the ring |
| 8. Follow your waypoint | he is 20 m nearer, on foot or in a vehicle |

- The destination is the first call for help, else the nearest dealer of the yard. When the call ends or the dealer closes, the ring goes to another place.
- A zombie within 40 m brings the step of the fight. His progress stays.
- When no zombie comes, the map follows after 25 s. The step of the fight comes back at the next contact.
- After 12 s without progress the key gets brighter.
- A door that the dead break, or a zombie that pulls him out of a car, comes before each step.
- Each name has its own first evening. After a death or a reload it goes on at the same step.
- The page Guide has "Skip First evening" and "Repeat First evening". The key K switches all hints off.
- Who played before sees nothing of it. The time of day and the weather do not change.

## How it works

- `game/guide/evening.gd` has the steps. `game/people/first_steps.gd` stays the only place that decides what shows. `guide_start.gd` is gone.
- The server says with `welcome.beginner` who is new. The protocol stays 18. With an older server the kills and the purse decide, as before.
- The same card lies on the world map during step 7. The map keeps the player in the middle and shows the ring.
- `data/ui/evening.webp` has eight pictures, 37 kB. The words and the key show also when the picture is late.

## Checks

- `test_evening.gd` (new): all eight steps by their deeds, the fight first, the help for a friend and a yard without a zombie. Also death, a reload, another name, a call that ends, skip, repeat, K, a new key and a new language.
- 3 languages, 5 window sizes and 4 sizes of the HUD: the card has a place and lies on no part of the HUD. The same on the real map with 3 sizes of the HUD.
- `test_people.gd`: who is new with an old and with a new server.
- Server: the 11 tests of the lesson.

## Known limits

- Nobody played it yet: no run with real keys and no new players. `tools/guide_play.mjs` has the eight steps, but only its still pictures (`--look`) ran.
- The time of a frame was not measured.
- The Latvian and Russian texts are drafts. A native speaker must read them.

## Pictures

Seven of the eight cards, in Russian. The card of step 7 is on the map below. The distance of 34 m is an example.

![The steps](img/2026-12-29-first-evening/steps.webp)

![The map and the page Guide](img/2026-12-29-first-evening/map.webp)
