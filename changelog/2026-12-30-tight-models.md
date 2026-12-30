# 18 MB less to load: the models have no more digits than an eye can see

Date: 2026-12-30.

## The fault

A first visit loads until the line of the player is empty: with 20 Mbit/s nearly a minute. A large part was waste. The models had each position, each normal and each texture coordinate as a whole 32-bit number. In `k16.glb`, the yard, this was 28 of 39 MB.

## What changes

The build packs the vertices of all models anew (`tools/geometry.mjs`). The numbers go to a fine grid, and Meshopt packs them with its filter for such numbers. The page needs no new code, so an open page of an older release can read the new files too.

| Largest error | |
| --- | --- |
| Position in the yard and in the houses | 0.12 mm |
| Position in a gun, a face, a vehicle | 0.008 mm |
| Normal | 0.02 degrees |
| Texture coordinate | 1/32 texel |

| MB with gzip | Before | Now |
| --- | --- | --- |
| `k16.glb` | 19.7 | 13.8 |
| `arsenal.glb` | 10.7 | 8.6 |
| `chars_m.glb` and `chars_f.glb` | 10.0 | 7.9 |
| `weapons.glb` and `attachments.glb` | 8.1 | 6.1 |
| `kvartal.glb` | 2.4 | 1.5 |
| The 7 bodies of the zombies | 40.0 | 37.4 |
| All 32 models | 128.4 | 110.5 |

A second effect: the frames of the windows had two faces with less than a hair between them. Near the eye they showed as a pattern of dark and light lines. Now both faces are in the same place, and the frame is clean.

Each player loads the changed models again one time. The store of the page then takes out the old ones.

## Checks

- A first visit with a host of 20 Mbit/s that packs all files, one visit of each version on Linux: the first picture came after 62.4 s, now after 53.9 s.
- Stills of both versions: 8 places at the houses, 4 faces at 0.6 m, the hands and the gun. The only difference is at the frames of the windows.
- `web/test/geometry.test.mjs`: the page reads the same model, to the limits of the table above.
- The suites of all parts that use a model: site, destruction, territory, players, weapons, zombies, vehicles, lamps, cover.
