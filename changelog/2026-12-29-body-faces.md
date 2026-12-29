# The faces of the menu are on the bodies in the game

Date: 2026-12-29. Issue: [#164](https://github.com/edgarMeinart/Kalkune/issues/164). Models: the branch `feat/body-faces` of `kalkune-16`.

## What changes for the player

| | Before | Now |
| --- | --- | --- |
| Looks 0, 1, 2, 3, 4 | One face with different hair | The head, the hair, the brows and the clothes of each portrait. Looks 0 and 2 wear glasses. Look 4 has a stocky body of his own |
| Look 10 | The grandfather with the cap | A young man in a brown quilted jacket with an open collar |
| Look 12 | The body of look 3 | A body of his own: glasses, a white T-shirt, grey jeans |
| Looks 5, 6, 7 | One face, light hair, bright blue shirts | The face of each portrait: look 5 is older. Dark hair with a tail for 5 and 7, darker clothes |
| Looks 8, 9, 11 | | No change |
| People of the server, dealers | | No change. They keep the old bodies, so no stranger has the face of a player |

Left the portrait of the menu, then the body from the same place, from the front, from two sides, and the whole person:

![](img/2026-12-29-body-faces/seven.webp)
![](img/2026-12-29-body-faces/others.webp)

These are still pictures from Blender with the points and the textures of the new model files, at the 256 px of the web build. They are not from the game.

## How it works

- The shape of a head comes from places in the portrait (eyes, brows, nose, mouth, chin, outline, ears). A script finds the amounts of the MakeHuman targets and the camera of the picture. The places differ by 1 px of the portrait in the mean.
- The skin is the MakeHuman skin in the tone of the portrait. The marks of the face come from the portrait of the menu, without its light. No photo was used, and no photo is in a repository.
- The hair is a part of the head that stands off the skull, with cards of strands on it. The fringes of looks 3 and 12 follow lines of the portrait. Look 6 keeps the hair of MakeHuman in another colour.
- The stocky body of look 4 grows round the bones and only a little under the plate carrier. No point of his clothes comes out through it in the rest pose.
- `chars_meta.json` has 22 looks. 0 to 12 are those of the menu, 13 is the grandfather, 14 to 21 are the old bodies of 0 to 7. `folk` gives the look for each number of a person of the server (`players.folk_body`). `mask` names the bit of the hidden skin when it is not the number of the look, so there is no limit of 15 looks any more. `Bodies.SAME` is gone.

## Cost

| | Before | Now |
| --- | --- | --- |
| Download of the two body files in the web build | 10.71 MB | 13.44 MB |
| Meshes of a look of 0 to 7, 10, 12 | 7 (5 for look 10) | 4 (3 for look 10) |
| Triangles of looks 0, 1, 2, 3, 4, 12 | 29586, 24832, 39356, 29512, 30819, 29512 | 26722, 23886, 35828, 28206, 27491, 28598 |
| Triangles of looks 5, 6, 7 | 30820, 26853, 30671 | 25326, 24325, 25181 |
| Triangles of look 10 | 23020 (the grandfather) | 28397 |
| Bodies on the thread of the game, headless on Linux | about 300 ms | about 370 ms |
| Shader files, forms of the vertices | | No new ones |

## Release

The models go first (`tools/models.mjs push`), then the page. The server needs no change: it knows the looks 0 to 12, and an old page keeps its own model files.

## Checks

- Tests `players`, `folk`, `weapons`, `squads`, `menu`, `interface`, `textures` and `web/test/body.test.mjs` pass.
- The meshes, the masks and the coarser levels of the 12 people of the server were compared with the old files: the same arrays.

## Known limits

- The bodies were not seen in the running game yet, and the frame time was not measured.
- The figure is the same for all men but look 4.
- The arms of the first-person view are the same for all looks, also for look 4.
- The sides of the hair of looks 5 and 7 are tight; the loose hairs of the portrait are not there.
