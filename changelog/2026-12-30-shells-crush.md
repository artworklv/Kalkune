# The BTR rolls over who crawls and who stands behind it, and a strike does not stop the game

Date: 2026-12-30. Pull requests: [302](https://github.com/edgarMeinart/Kalkune/pull/302), server [77](https://github.com/edgarMeinart/kalkune-16-server/pull/77). Reports of the owner: crawling zombies are not crushed; in reverse the BTR crushes nobody; the game stops for 1 to 4 s when the shells of the artillery land. Needs the new server for its full effect (the protocol stays 19).

## What a player sees

- The BTR kills each zombie but a boss from 1.5 m/s on: standing or crawling, forward and back.
- The shells land without a stop of the picture.
- A shell that hits a house breaks it where it hits. On the roof it goes through and opens the roof and the storey below it (a hole of 4.2 m, before 3 m at the top of the roof only). Beside a wall it opens that wall and digs a crater.

## The causes

**The BTR.** The page keeps each zombie 0.33 m before the *box* of the hull, so that no body stands in the armour (`game/zombies/hulls.gd`). The test for a hit looked for a touch of a body 0.3 m wide with the *plates* of the hull. The lower plates of the nose and the tail go back under the box: a crawling body was up to 0.9 m away from them and never touched them. Who stood was 3 cm away, and in reverse the BTR goes only 5 cm in a step. Also, the reverse gear ends at 3 m/s, and a sure death needed 4.2 m/s. Now the test uses the same box (`_meets_box` in `game/vehicles/vehicles.gd`), and the BTR kills from 1.5 m/s on (`ROLL_MIN`, the same in `cars.rs` of the server). The car stays as it was.

**The stop.** Two causes:

1. The walls with holes have shaders of their own. The game made them at the first hole: two frames of more than 1 s. Now the loading page makes them with the others (`cut_samples` in `game/territory/materials.gd`): 6 more programs.
2. At each hole the game read all triangles of all house bodies of all loaded tiles and looked at each lamp of the town. Now the worker writes the box of each body into the tile (`web/src/territory/solid.js`), and only the bodies that the new hole reaches are cut, one in a frame (`game/territory/houses.gd`).

## Measurements

The web build (debug) in Chromium on the Linux computer of the developer (NVIDIA), 8 shells at the place of the strike of the owner (-1458, -1616), 45 m away. The longest frame after each shell, ms:

| Shell | Before | Now |
| --- | --- | --- |
| 1 | 1145, then 1037 | 96 |
| 2 | 253 | 73 |
| 3 | 151 | 39 |
| 4 | 164 | 43 |
| 5 (street) | 56 | 65 |
| 6 | 159 | 46 |
| 7 | 158 | 44 |
| 8 | 177 | 68 |

The computer had more other work in the second run: a calm frame took 15 ms, before 7 ms.

![After the strike: each house is open where a shell hit it](img/2026-12-30-shells-crush/houses.webp)

## Checks

- `game/tests/test_crush.gd`: a zombie that stands before the hull as the real ones do, crawling and standing, forward and back, at three places of the bumper. With the old code 11 of these checks fail.
- `game/tests/test_territory.gd`: a hole reads only the bodies that it reaches.
- The web build with the real zombies: a crawler and a walker, before and behind the BTR, all die at about 1.6 m/s, in reverse too.
- The tests of the server: a shell on a roof, at the foot of a wall and in a field; the BTR at 1.4, 1.6 and 3 m/s.

## Known limits

- The simple houses without rooms (2746 of 7559) do not break (requirement 51).
- Not measured on the Mac of the owner.
