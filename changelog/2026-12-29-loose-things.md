# The loose things of the fields move

Date: 2026-12-29. Issue: [#182](https://github.com/edgarMeinart/Kalkune/issues/182). It needs a server with the messages `tmove` and `thome`: an older one closes the link of a page that pushes a thing. The protocol number does not change.

## What changes for the player

A vehicle pushes what stands in the fields and yards, by both masses and the speed. It gets the same push back, at most 65 % of its speed. Light things fly and roll, heavy ones slide and turn. A rocket or C4 throws them too. Before, a barrel stopped a vehicle as a wall.

| Mass | Things |
| --- | --- |
| 22 to 65 kg | barrels, crates, beehives, grills, tyres, goals, feeders, swings, planks, log benches, tables, dog houses, compost bins, cold frames |
| 110 to 240 kg | engine parts, scrap, troughs, bath tubs, sacks, carts, hay rolls |
| 350 to 650 kg | harrows, log piles, wood piles, haystacks, concrete rings, seeders |
| 900 to 1800 kg | car wrecks, trailers, tractors |

These are 38 kinds with 10 081 pieces on the map. Wells, foundations, silage pits, towers, huts, greenhouses, heaps and stumps stay where they are. The 443 clothes lines of the yards break at the push of a vehicle, as a thin post does.

## All players see the same

The page that pushed a thing moves it and tells its place 10 times a second. The server checks each step, keeps the last place and gives it to a page that comes later. When a page leaves, its things fall to the ground where they were. At most 16 things move for one page and 64 for all. At most 512 stay away from their home; then the oldest one goes home, but not onto a player.

## Measurements

- A test drives the car and the BTR at 30 km/h into seven kinds. No vehicle rises more than 0.05 m. The heavier the thing, the shorter its way.
- The time of a physics step of the vehicles, median on a desktop computer. Car on an empty road: 0.169 ms before, 0.175 ms after. With 60 things that rest beside the car: 0.171 and 0.210 ms.
- Web build on the real tiles, the BTR at 30 km/h with the real gas key, two pages: a barrel, hay rolls, a cart and a tractor wreck moved. The lift was at most 0.01 m. When all things lay still, both pages had the same places. While one hay roll still moved, they differed by 0.03 m. A third page that came later had the same places.
- Web build with the car at 30 km/h: a barrel, hay rolls, a cart and a tractor moved. The tractor stops the car. The lift was at most 0.02 m.

![The BTR throws hay rolls aside](img/2026-12-29-loose-things/hay.webp)
![The same on the page of another player](img/2026-12-29-loose-things/hay-other-page.webp)
![After the push of a tractor wreck](img/2026-12-29-loose-things/tractor.webp)

## Known limits

- A thing that moves goes through a player and does not hurt him.
- Harrows, crates, tyres and some other kinds had no box before. Now they also stand in the way of a player.
- The frame time in the web build before and after is `Not measured`.
