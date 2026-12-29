# The war report after a long absence

Date: 2026-12-29. Part of [#113](https://github.com/edgarMeinart/Kalkune/issues/113) and [#157](https://github.com/edgarMeinart/Kalkune/issues/157).

## What changes for the player

- You come back after 2 h or more. Below its usual lines, the war report names the sectors without a road to Home. Nobody new comes there.
- It also names the held sector that is weak now, so you know where to go first.
- After more than a day it begins with the days since your last visit, and how many sectors fell or came free.
- On the map, the card of a sector without a road says which sectors open one. The card of the weak sector says that few of the dead hold it.

The report needs a server with the event `report`, from 2026-12-29 on. With an older server the page is as before.

## How it works

- The server sends `news` and then `report`. The page adds at most three lines to those of `news` (`game/people/away.gd`).
- `welcome.war.routes` and `route` tell which free sectors have no road, and the way that opens one (`game/sectors/sectors.gd`).

## Checks

- `tools/check.sh`: 17,100 checks passed, and one of the tyre marks failed while other jobs ran. The tests of the vehicles alone passed, 335 of 335.
- The longest report, with four lines of the server, fits in a window of 1280 × 720 in each of the three languages.
- The web build joined a private server, and the player came back after 80 h, in three languages. The page had no fault.

![The paper in English](img/2026-12-29-away-report/paper-en.webp)
![The paper in Russian](img/2026-12-29-away-report/paper-ru.webp)
![The card of a sector without a road](img/2026-12-29-away-report/card-birk.webp)
![The card of the weak sector](img/2026-12-29-away-report/card-sidings.webp)

## Known limits

- A native speaker did not check the Latvian and Russian lines.
- A break of a road during the game changes only the card. There is no title on the screen.
- The page does not show the front line of the last visit (`line` of `report`).
