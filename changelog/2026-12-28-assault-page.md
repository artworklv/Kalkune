# The fight for a sector in the page

Date: 2026-12-28. Issues: [#110](https://github.com/edgarMeinart/Kalkune/issues/110), [#115](https://github.com/edgarMeinart/Kalkune/issues/115) and [#116](https://github.com/edgarMeinart/Kalkune/issues/116), the page part.

## What changes for the player

The server must send the war for the sectors. The server of today does not, and this page needs protocol 18.

- **An assault:** you see the countdown, the wave, the attackers that are left, the defence and the lives. Bosses have their health below the name of the sector. When you leave, the fight goes on as numbers, and the page says nothing about a win.
- **Holes:** the ground swells, then it breaks, and the dead climb out of a dark hole. Dust rises from an open hole all the time. A closed hole is loose soil.
- **The last hole:** a grenade cannot shut the last hole of an assault. Earth flies out of it, and the page says "The last hole stays open".
- **Take a sector back:** find a hole and stand at it. Hold the use key for 12 s, and it is shut. Two players need 6 s.
- **The flare:** when all holes are shut, hold the use key at the strongpoint for 5 s. Then you have time to reload and to take cover. Press the same key again when you are ready.
- **The end:** the title names the sector, and the money shows. The profile counts the freed sectors.
- **The use key:** a wounded person goes first, then a charge, then a hole, then a vehicle.
- **Holes and rails:** no hole opens between the rails. The south hole of the railway sidings is now 11 m away from its old place, in the grass.
- **Late players:** a page that joins in the middle of a climb shows the middle of the climb. All pages show a climb at the same moment.
- **A lost squad:** when nobody of you is left, but the sector has a defence, the page says "The squad has fallen. The defence holds on alone".
- When a zombie still waits for a free place, the page says "More of them are on the way".
- The button of the great siege says why it does nothing. A lost siege says why when somebody still lives.

All texts are in English, Latvian and Russian.

## How it works

- `game/zombies/zombies.gd` keeps the great siege and each assault apart. Before, an assault replaced the state of the siege. `fight()` gives the fight at the player.
- `game/zombies/burrows.gd` and `burrow.gdshader` draw all holes with one draw call. The depth is only in the picture. The broken ground is a part of [#119](https://github.com/edgarMeinart/Kalkune/issues/119).
- Only the page of the nearest player looks at a new hole, with one ray for each look. It refuses a place with a thing on it, or without loaded ground.
- `net.server_time()` is the clock of the server. It uses the snapshots and half of the round trip.
- `game/sectors/sector_work.gd` knows what the use key does for a sector. The server counts the time and the hands.
- In `stage.holes` of the server 1 is an open hole. The page of #111 read it as a shut hole. We repaired this.
- `welcome.war.stages` is a list of pairs. The page expected a table, so a late join lost the stage. We repaired this.
- No grass grows in a hole.
- `data/sectors.json` has 11 sectors with live fights now, the same file as on the server.
- `tools/burrows.mjs` opens each spot of the list once in a page without a window.

## Checks

- `tools/check.sh` passed before the last repairs: 11087 checks of the game and 112 tests of the worker. After them we ran only the tests of the changed parts.
- We broke the new code in 11 places, one after the other. The tests found 10 of them. The last line had no effect, and we removed it.
- `tools/burrows.mjs` opened all 608 spots of the 29 sectors. No spot is under a roof, in a house, in water, on a thing or on a slope above 20°. A control list with 4 bad spots (in house 16, on its attic floor, in the air, in the lake) gave 4 faults, and its good spot gave none.
- Two pages at one assault, the second one 60 ms farther from the server in each direction. The start of 12 climbs differed by 3 ms in the median and by 26 ms at most. The limit is 100 ms.
- One assault of the front on a private server: the warning, 3 waves with 69 zombies, "The sector holds". No fault in the console.
- The player left an assault. After 30 s the page showed the numbers. He came back, and the fight went on.
- The player did not fight. After his last life the page said that the squad has fallen, and no zombie or hole stayed.
- One player freed the railway sidings (level 2) from the first hole to the reward on a private server (`m1` at 2442a78). A script pressed the real keys and the real mouse button. It took 357 s and 46 kills, without a death. The stages took 33 s, 169 s, 28 s and 127 s. The reward was 600 Ls. No fault in the console.

## Frame time

48 zombies before the eye with and without 6 open holes, 1920 × 1080, by turns, 8 pairs of 400 frames. Linux computer, release build, other programs ran.

| | Median of 8 means |
| --- | --- |
| Without holes | 10.70 ms |
| 6 open holes | 10.65 ms |

The difference of the pairs is between −0.42 and 0.19 ms, so the cost is below the noise. The time on a Mac: `not measured`.

## Known limits

- No person played it. A script turned the view and looked for the zombies. The keys and the mouse button were real events of the browser.
- In high grass you see a hole only from some metres. The mark of the HUD shows it from 80 m in an attempt. In an assault the holes have no marks.
- The page does not know how many players are ready, because the server does not send this number.
- Nobody saw "The last hole stays open", a refused spot and "More of them are on the way" in the web build. Tests cover them.
- No native speaker read the new Latvian and Russian texts.
- With more than 8 holes near the player, grass can stand in the far ones.
- A page that joins in the middle of the counter attack shows no bar of the zombies. The server does not send their total.
- After a new link in stage 3 you must say "I am ready" again. The server forgets it when you leave.
- M1 has no walls and no turrets, so stage 3 does not speak of building.

## Pictures

An assault on the lake road farms, a private server:

![Wave 1](img/2026-12-28-assault-page/assault-wave.webp)

![The dead climb out of a hole, 15 m away, enlarged](img/2026-12-28-assault-page/climb.webp)

![The fight at the holes](img/2026-12-28-assault-page/assault-fight.webp)

![The player left: the fight goes on as numbers](img/2026-12-28-assault-page/assault-numbers.webp)

![The sector holds](img/2026-12-28-assault-page/assault-end.webp)

![The squad has fallen](img/2026-12-28-assault-page/fallen.webp)

The railway sidings, level 2, from the first hole to the end:

![The start of stage 2](img/2026-12-28-assault-page/stage-2.webp)

![The use key shuts a hole](img/2026-12-28-assault-page/dig.webp)

![The holes are shut](img/2026-12-28-assault-page/holes-shut.webp)

![The flare](img/2026-12-28-assault-page/flare.webp)

![Stage 3: get ready](img/2026-12-28-assault-page/rocket.webp)

![Ready](img/2026-12-28-assault-page/ready.webp)

![The counter attack](img/2026-12-28-assault-page/counter-attack.webp)

![The sector is free](img/2026-12-28-assault-page/freed.webp)
