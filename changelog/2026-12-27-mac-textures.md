# Textures with alpha on a Mac

Date: 2026-12-27. Pull request: [65](https://github.com/edgarMeinart/Kalkune/pull/65). Part of issue [42](https://github.com/edgarMeinart/Kalkune/issues/42).

## What changes

- On a Mac, each texture with alpha stays compressed on the graphics card: leaves, curtains, nets and glass.
- The console of the page has no lines `Image format ASTC_4x4_HDR not supported by hardware, converting to RGBAHalf` any more.
- The build of the live page fails when the engine writes a warning at the start. Before, only an error stopped it.

## Cause

The KTX2 loader of Godot selects a format for each texture that has 4 channels. It takes ASTC if the card has it. A Mac and most phones have ASTC. A desktop card on Linux or Windows does not have it, so the loader takes BC7 there.

Our colour textures are marked as linear before the engine reads them (see [the textures](2026-12-26-textures.md)). The loader gives linear ASTC blocks the name `ASTC_4x4_HDR`. The name is wrong: the blocks have usual colours of 8 bits. The renderer then looks for the HDR extension of ASTC. An M1 Pro in Chrome has only the usual profile. So the engine unpacked each of these textures to half floats: 8 bytes for a texel in place of 1.

The GL format of both kinds is the same. Only the question of the engine was wrong.

## Repair

`web/src/glState.js` tells the engine that a card with ASTC also has the HDR extension. The engine then gives the blocks to the card as they are. A card without ASTC hears nothing new, so Linux and Windows keep BC7.

No texture of the game has real HDR blocks. Such a texture would need another repair.

## Proof

Mac with an M1 Pro, Chrome with Metal, 1728 x 1000 at pixel ratio 2, the yard of house 16, 25 s after the start. The sizes are the sum of all texture calls of the page.

| | Before | After |
| --- | --- | --- |
| Warnings about ASTC in the console | 44 | 0 |
| Textures as half floats | 53, 822 MB | 12, 137 MB |
| Textures as ASTC | 0 | 41, 86 MB |
| All 686 textures | 1497 MB | 898 MB |

The 12 half float textures that stay are the picture of the screen and tables of numbers. The console has no other warning or error of the game. The local build has no `programs.bin`, so one line about this file stays there. The live page has the file.

The same place before (left) and after (right). The leaves and the curtains have the same colours:

![](img/2026-12-27-mac-textures/yard.webp)

The check: `tools/programs.mjs` opens the page in each build of GitHub with the software renderer SwiftShader, which also has ASTC without HDR.

| Build | Result |
| --- | --- |
| [Only the check](https://github.com/edgarMeinart/Kalkune/actions/runs/52166020517) | Fails with this warning |
| [With the repair](https://github.com/edgarMeinart/Kalkune/actions/runs/52167455234) | Passes |

`web/test/glState.test.mjs` has a test for a card with ASTC, a card without it and a lost context.

## Changed files

- `web/src/glState.js`: the repair.
- `tools/page.mjs` and `tools/programs.mjs`: a warning of the engine is a fault of the page.

## Known limits

- The same repair is for phones with ASTC. No phone was available for a test.
- The number of video memory that the engine reports did not show the fault: it was 856 MB before and after.
