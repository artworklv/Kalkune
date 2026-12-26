# The foundation of the port to Godot

Date: 2026-12-26. Pull request: [#1](https://github.com/edgarMeinart/Kalkune/pull/1).

## What changes

A page with Godot 4.7.2 shows the model of the site (`k16.glb`: houses 16, 18, 20, 14, 22, the water tower, the garages, the pond).
There is no player, no game server and no light of the game yet.

- `web/src/unpackGlb.js`, `flattenGlb.js`, `unpackWorker.js`, `loader.js`: the worker of the page downloads a model and makes it readable for Godot.
- `game/core/glb.gd`, `game/core/files.gd`: the static models without `GLTFDocument`; the files of the page.
- `tools/models.mjs`, `models.lock.json`: the models are assets of a GitHub release, with their SHA-256.
- `AGENTS.md`: the rules and the requirements of the old game; `docs/parity.md`: the state of each requirement.
- `.github/workflows/pages.yml`: checks for each pull request, deployment from `main`.

## Measurements

| `k16.glb` (73 MB) | Time |
| --- | --- |
| `GLTFDocument`, headless on the desktop | 169.2 s |
| `glb.gd`, headless on the desktop | 1.1 s |
| In Chromium (RTX 4060): download from this machine and unpacking | 1.4 s |
| In Chromium: the meshes, the textures and the nodes | 1.7 s |

## Screenshots

![](img/2026-12-26-foundation/house16-first.webp)

## Known limits

- 14 199 draw calls: each mesh is a node. Correction, same day: this page gave 1 frame per second. That was the browser, which draws a covered window once in a second. Without this limit the page has 53 frames per second (17.8 ms, RTX 4060, 1280 × 720).
- The light is a placeholder: the facade is too dark.
- GitHub Pages needs a public repository on the plan of the owner: the repository is public, as the old one.
- `index.wasm` of the engine has 39.5 MB before the compression of the host.
