# A distant Siren keeps her dress as she lands

[Issue #274](https://github.com/edgarMeinart/Kalkune/issues/274) · [Earlier change to distant crowds](2026-12-30-crowd.md) · [Replacement cast in Blender](https://github.com/edgarMeinart/kalkune-16/pull/102)

When the Siren crouched, the hem of her dress stretched into long spikes behind her. This happened with both the current and replacement models. At a distance, the shader kept only the strongest bone at each vertex. Cloth near the pelvis could lose almost half of its connection to the moving leg.

## The same landing in the browser

The original is on the left in each pair. The fix is on the right. The first pair brings the far mesh up to 3.25 m for inspection. Both use the current game files and frame 5 of `LeapLand`.

![The far mesh on landing before and after the change](img/2026-12-30-zombie-cloth/hem.webp)

The two rows below use the levels the game chose at 9.6 m and 25.5 m. Both rows are enlarged crops of the 1600 × 1000 game. The gun is hidden in all the pictures.

![The same landing at both real distances](img/2026-12-30-zombie-cloth/distance.webp)

The following pairs use the replacement Siren at the same place. They show the far mesh at 3.25 m while she gets up from her back and while she lands.

![Getting up](img/2026-12-30-zombie-cloth/rise.webp)

![Landing](img/2026-12-30-zombie-cloth/landing.webp)

## How it works

The worker in `web/src/zombieRig.js` starts with the same cutoffs. The middle level keeps weights of one fifth or more. The far level keeps the strongest weight, including ties. It checks where taking away a weaker bone would pull the vertex. If the estimated displacement exceeds 36 mm or 96 mm, respectively, it tries again with the next bone. These distances each project to about two pixels at the start of the corresponding level at 720p and 72° vertical field of view.

The worker samples five poses per second and the last frame of each clip. For each pair of bones, it keeps the poses with the greatest difference in each of the three axis directions and the greatest difference in translation. The calculation runs once per mesh on load. `game/zombies/rig.gd` tells `body.gdshader` which rigs have already gone through this step. Older packs keep the previous shader rule. The game uses one shader as before.

## Checks and limits

- `tools/check.sh` passed 28,766 assertions across 75 Godot suites, 188 web tests, 13 MCP tests and 67 Python tests on main at `ef138a7` with this change. Debug and release web exports passed. New tests in `web/test/zombieRig.test.mjs` check a hem and a knee with the same weights, a translation, a tie, an unsorted blend and an unchanged near mesh. `game/tests/test_zombies.gd` checks the material on all three levels.
- The local browser captured 64 views at eight poses, two distances, two sets of models and two builds. The locked files, binary clips, near meshes, hit tables and animation palettes were identical within each comparison.
- A separate measurement applied all retained frames to each vertex of both lower levels. It compared each result with the full blend on the **same mesh**. There were 149,870,862 samples from the current cast and 135,964,977 from the replacements. The table shows the largest displacement in any frame. The last column counts the bone influences still removed out of the ones removed before.

| Cast | Level | Before | After | Savings retained |
|---|---|---:|---:|---:|
| Current | Middle | 378.6 mm | 52.5 mm | 22,757 / 25,674 |
| Current | Far | 788.3 mm | 135.9 mm | 21,720 / 23,938 |
| Replacement | Middle | 356.8 mm | 40.8 mm | 21,576 / 23,559 |
| Replacement | Far | 759.9 mm | 113.0 mm | 18,331 / 20,231 |

The worker estimates motion from samples. A frame between them can exceed the target. For these clips the largest measured displacement projects to 2.89 pixels or less at the nominal transitions. This estimate uses the length of the 3D displacement at the body’s distance. It excludes differences in topology between levels, additive hits and ragdolls. The game still uses a coarse mesh at long range.
