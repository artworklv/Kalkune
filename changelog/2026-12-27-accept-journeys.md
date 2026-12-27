# Acceptance of the play, part 3: the calls for help and the journeys

Date: 2026-12-27. Pull request: [#24](https://github.com/edgarMeinart/Kalkune/pull/24)

## How it was played

Web build in Chromium without a window, 1280 × 720, a private local server of protocol 17 (ef0a6fe). Keys, clicks and the mouse are real input events; commands of the page bring the player and his car over long ways and turn his view. The server was changed for the tests: short waits, one chosen kind (`K16_CALL_FAST`, `K16_CALL_END`, `K16_TRIP_KIND`, `K16_AMBUSH_FAST`), the health of the zombies × 0.15 to 0.3, and the missing entry `reactions.folk`. One page each.

## Result

| Kind | Steps that were played | End |
| --- | --- | --- |
| Call, escort | reach, fight, lead | Uncle Kolya and Tolik walk with the player from the garages to house 16; 1900 Ls after a start with 1000. In the run before, both died: nobody lifted them |
| Call, supply | reach, fight, find, bring | The first aid kit found and handed over; 1625 Ls |
| Journey, medicine | reach, find, bring | The case lies among sleepers; reward 500 Ls and a shared life |
| Journey, silent | reach, find, away | The accordion, 500 Ls |
| Journey, signal | three times reach, knock, hold | Three transmitters in the south, in Dārza iela and in Randene, 25 s of zombies at each |
| Journey, hunter | find, find, reach, fight | The Postman is down |
| Journey, last stand | reach, find, bring, fight, choose | The drum handed over, three zombies, the vote by key 7 |
| Journey, convoy | reach, drive | The marked car with the eggs to Ķieģeļu iela |
| Journey, evac | reach, board | **Not finished**, see below |

- Sleepers of a nest: 12 lie there; a crouched walk past them wakes none, a burst wakes all 12.
- The engine misses in a bank of fog: 2 of 48 samples with a miss, the engine speed falls from about 4000 to 800, its sound plays 3 times.

![Calls and journeys](img/2026-12-27-accept-journeys/journeys.webp)

## Limits

- Evac: the person says yes and follows, but she never sat in the car in these runs. The script of the test is the cause that is known: it lifted the player to 80 m for a moment, so she lost him, and the car stood 11 m away (the server lets her in up to 8 m). That a survivor rides in a car is therefore still not seen in the web build.
- The texts are those of the authored plans. Those of the language model need a key, which the test server does not have.
