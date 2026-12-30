# The first look at the far city does not stop the game

Date: 2026-12-30.

## The fault

The city on the other bank is a picture of a second camera, and the river has a third one. Each of these pictures had 16 x 16 pixels until the first look. Then it got its full size, and the engine made all its things ready in the same frame. This frame was 0.15 to 0.25 s long, one time at the first look at the city and one time at the river.

## What changes

- The game draws the city once into both pictures before the player joins (`TownCity.prepare` in `game/territory/city.gd`).
- A parked car gets a look in each fourth frame, not in each one.

## Checks

The page ran at half speed in Chrome on Linux. At the arrival at the lake road the longest frame was 176 and 229 ms before. Now it is 94 ms, and the city is in none of the long frames.

In a fight with the BTR against 26 zombies there is no clear change. A frame took 38.5 and 32.9 ms before, and 35.5 and 31.2 ms now.
