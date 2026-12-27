# Artefacts: the lake from below

Date: 2026-12-28. Pull request: [#75](https://github.com/edgarMeinart/Kalkune/pull/75)

## What changes

- **No upright stripes on the surface when you dive in the lake.** Before, long bent stripes in the colours of the bank covered the surface over the diver.

## Cause

The mirror of the lake sends a ray up from each point of the surface and looks for it in the picture. From below, this ray has no sense: it went along the picture and collected stripes. The shader now makes the mirror only when the eye is over the water (`game/plants/water.gdshaderinc`). A diver sees the plain lower side of the surface.

The old game shows no surface at all from below, so there is no picture of it to copy.

## Checks

- The same view on `main` and on this branch, in the web build on a Mac.
- The Godot tests of the module `territory` passed (61).
- No automatic check: the fault is only in the picture.

## Pictures

Left before, right after:
![The lake from below](img/2026-12-28-lake-from-below/under.webp)
