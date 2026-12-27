# Puddles without straight edges, the step between the roofs of the garages

Date: 2026-12-27. Pull request: [31](https://github.com/edgarMeinart/Kalkune/pull/31)

## What changes

- In the yard of the garages a puddle goes on over the bare edge of the lawn. Before, it stopped at the border of a triangle, and white polygons lay there in rain and snow.
- The step across the right row of garages is not a row of black dashes any more.

## Cause

- Only the materials of asphalt and dirt held water, the bare edge of the lawn between them did not. The edge now takes the same puddle and loses it 0.3 further in the lawn (`weather.gdshaderinc`).
- The sheets of two garages have a step of 4 cm. The black inside under the higher one was seen in every second group of pixels. The worker of the site hangs a hem of 5 cm on the straight ends of the sheets (560 triangles for all garages, `hemmed` in `site.js`).

## Checks

- The same views in a build of `main` and in this branch, snow at 14:00 and noon: the pictures.
- Worker tests of the hem pass (`web/test/rims.test.mjs`); the 32 checks of the site pass in Godot.
- The frame time was not measured for this change.

## Known limits

- A concrete slab beside a street of the town still ends its puddle in a straight line (third picture): the repair works only where the lawn has its bare edge.
- The black line along the ridge between the two back to back rows on the left stays: there the sheets end in waves, and a hem would cost many triangles.

## Pictures

Left before, right after.

![](img/2026-12-27-artefacts-puddles/garages.webp)

![](img/2026-12-27-artefacts-puddles/yard.webp)

![](img/2026-12-27-artefacts-puddles/slab.webp)

![](img/2026-12-27-artefacts-puddles/roof.webp)
