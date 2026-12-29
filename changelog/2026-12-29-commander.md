# The commander of the horde on the page

Date: 2026-12-29. Issue [#150](https://github.com/edgarMeinart/Kalkune/issues/150), for the orders of [#145](https://github.com/edgarMeinart/Kalkune/issues/145), [#146](https://github.com/edgarMeinart/Kalkune/issues/146) and [#147](https://github.com/edgarMeinart/Kalkune/issues/147).

## What changes for the player

- One of four commanders leads the horde: the Dispatcher, the Stationmaster, the Forester or the Foreman. Each one has his own sign.
- He speaks on the radio in English, Latvian or Russian. His moments are a warning, a won or lost sector, a destroyed nest, a cut road, and the start of his command. It is a text with the usual sound of the radio.
- He speaks at most once in 5 min and never during an assault. A call for help goes first. A line that waits for more than 20 s does not come.
- The map has a card. It shows who commands, what the horde does now, and his last four orders with their results. It shows his habit and what helps against it when the server says that the players know them.
- The maps have marks for a nest, a cut road, a stronger sector, a sector that the horde gave up, scouts and a feint. Each mark has its own pictogram, so nobody needs its colour. Who is near sees a cut road, a nest and the place of the scouts in the view too.
- A warning tells of a boss: a title, a howl and a line below the time.
- The option "Voice of the horde" on the page of the front is on, text only, or off.

A server without a commander changes nothing on the page.

## How it works

- The module `game/commander/` hears `horde`, `roadblock`, `raid` and the rows of the sectors. `docs/modules.md` has its rules.
- The page selects the line. All pages use the same seed, so players usually read the same words.
- A feint has its name only after the server says so. A feint that nobody was near counts as an attack that the sector held.
- "Stronger" means that the strength of a held sector grew by 15 points in 5 min. The server does not say if it was an order.

## Checks

- The tests of the change passed: `commander` 684, `map` 1,503, `front_map` 3,995, `people` 260, `sector_hud` 2,360, `sectors` 128, `gifts` 56, `menu` 71, `interface` 322. The complete suite runs in the CI.
- `tools/commander.mjs` ran the debug web build against a private server with a commander, before and after the merge with `main`. The war file of the server got the orders before the player joined.
  - A page that joined in the warning knew the commander, his habit, the nest and the attack. The attack had no name of a feint until its first hand.
  - The player came near a cut road and read the line. He shot the 7 zombies with real mouse clicks, and the road was open. The tool turned his view, because a browser without a window has no mouse lock.
  - The server stopped and started again, the page joined again, and the next warning told of the boss.
- We looked at the map and the radio line at 1280 × 720 and 1920 × 1080 in the three languages.
- Before the merge with `main`, the page ran for 75 s in a warning on a server without a commander. It had no fault, no card and no mark of him.

![The line on the radio and the mark in the view](img/2026-12-29-commander/radio.webp)
![The map in Russian](img/2026-12-29-commander/map-ru.webp)
![The map in Latvian](img/2026-12-29-commander/map-lv.webp)
![The map at 1280 × 720](img/2026-12-29-commander/map-en-720.webp)
![The end of a feint](img/2026-12-29-commander/feint.webp)
![The road is open](img/2026-12-29-commander/road-open.webp)
![The warning tells of the boss](img/2026-12-29-commander/boss.webp)

## Known limits

- No native speaker read the 132 lines in each language.
- The warnings of a sector that players already see when they join have no line on the radio.
- The server does not send old orders, so the card of a player who joins has only those that still go on.
- The probe, the retreat, the help and the end of a nest have tests with made events. No run with a server showed them.
- Nobody measured the frame time and the number of render pipelines. The marks use the picture and the shader of the other signs.
