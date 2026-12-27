# The camera behind a car stays out of rooms, and leaves near the eye do not fill the picture

Date: 2026-12-27. Pull request: [35](https://github.com/edgarMeinart/Kalkune/pull/35)

## What changes for the player

- The camera behind a car or a BTR, and the drone, never go into a room, a wall, the ground or another vehicle. When something solid comes between, the camera is nearer in the same frame; when the way is free again, it goes back softly.
- Posts, wires, rails and fences do not move the camera.
- When a car stands with its back at a wall, the camera goes up a little and looks over the roof, and is not inside the car.
- Leaves, needles and boughs closer than 1.2 m fade, and are gone at 0.3 m: on foot too, and in the reeds and hedges. The trunk beside a player stays whole.
- A crown between the camera and your vehicle opens round the vehicle. The rest of the tree stays.
- The shaded inside of a crown is lighter when you stand in it. It was almost black beside a bright lawn.

## Causes

- The arm of the camera was one ray that did not know the panes of the windows. It went through a window, and the camera stood in the room. The old game has the same rule.
- Nothing made leaves near the camera thinner. A few cards of 0.5 m filled the picture. The old game does the same.
- The needles themselves are not darker than in the old game at the same place (see below), but the grass of the port is lighter, so they look blacker beside it.

## How it works

- `game/vehicles/boom.gd`: a ball of 0.2 m goes along the arm (`cast_motion`; layers world, doors, panes, vehicles). At a contact, rays beside it tell if the thing is thin: free on both sides, and its back is less than 0.6 m behind its front. Then the ball goes on behind it. The end of a wall is narrow but deep, so it counts.
- A broken window and an open door let the ball through. If the arm then ends under a ceiling, the map tells if this is a room, and the camera stays before it.
- `game/plants/veil.gdshaderinc`: the part of the leaves that goes, by the dither that the change from a near tree to its picture has. The pass for the depth uses the same rule, the shadow maps do not. The place of the vehicle is in two numbers of the global `plant_view` that were free. There is no new shader.
- `card.gdshader`: nearer than 8 m a leaf has at least 75 % of the light of the sky (all of it from 2 m). From farther away the crowns look as before.

## Checks

Same places, same hour, main, the old game and this change; Chromium on the graphics card, 1280 × 720, and at 3200 × 1800 (pixel ratio 2).

| | Main | After |
| --- | --- | --- |
| Moskvich, 4.6 m before a window of house 16, pane whole | camera in the room, 1.9 m behind the glass | outside, 0.33 m before the wall |
| The same, pane broken | in the room | outside |
| BTR with its back 5 m from house 16 | 0.7 m before the wall | 1.2 m |

Brightness of the needles at the eye as a part of the brightness of the grass beside them (linear, in the wood by house 22):

| | Main | Old game | After |
| --- | --- | --- | --- |
| Rain, 14:00 | 0.067 | 0.089 | 0.18 |
| Dusk, 16:54 | 0.044 | 0.074 | 0.14 |

Without the grass: the same needles of main have 1.3 to 1.4 times the light of the old game by day, in rain and at dusk.

The arm costs about 0.01 ms in a frame when the way is free and 0.06 ms when something is in it (3000 calls in the browser). The question to the map costs 0.2 ms and comes only when the camera is under a ceiling.

Programs of the page after the same ways: 516 before and after.

Time of a frame, median ms, `tools/speed.mjs` in turn (main, after, after, main): yard noon 7.3 and 6.9 → 6.9 and 6.4; yard at night 9.4 and 9.1 → 9.1 and 8.7; park noon 6.5 and 6.4 → 6.5 and 5.8. The view behind a vehicle in a crown, one run each: Moskvich in a spruce 7.4 → 7.1, BTR in a spruce 10.0 → 9.2, Moskvich in a lilac 8.8 → 8.3.

Recorded and looked at, before and after: Moskvich along the street with trees at dusk (30 s, 2500 frames), BTR through the yard and past the houses (25 s, 2300 frames), a run through the spruces at dusk (25 s, 2000 frames).

`test_vehicles.gd`: a wall, the end of a wall, a post, a wire, a rail, a gate of a fence, a pane, an open door, a hill, another car, the soft way back.

## Pictures

A car with its back to a window:

![](img/2026-12-27-camera-crowns/window.webp)

The camera behind a BTR in a spruce, behind a Moskvich in a lilac:

![](img/2026-12-27-camera-crowns/crowns.webp)

On foot in the rain: the park behind house 16, the wood by house 22, a lilac:

![](img/2026-12-27-camera-crowns/on-foot.webp)

At dusk:

![](img/2026-12-27-camera-crowns/dusk.webp)

At 3200 × 1800 (pixel ratio 2), a part of the picture:

![](img/2026-12-27-camera-crowns/ratio-2.webp)

## Known limits

- Fences, lamps, signs and trunks do not stop the camera, also a brick fence or a thick trunk: it can be inside one for some frames. A trunk near the camera of a vehicle fades as the leaves do.
- One pixel in ten of a crown before the vehicle stays, so a fine pattern lies over the vehicle. At pixel ratio 2 it is finer.
- At night without a lamp the needles are still black, as is all else there.
- The grass of the port is about 1.8 times as light (linear) as in the old game in the wood by house 22. This change does not touch it.
