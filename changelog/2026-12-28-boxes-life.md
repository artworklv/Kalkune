# Loading, pages in small windows, the map and the signal rocket

Date: 2026-12-28. Pull request: [#PR](https://github.com/edgarMeinart/Kalkune/pull/PR). Part of [#44](https://github.com/edgarMeinart/Kalkune/issues/44), [#55](https://github.com/edgarMeinart/Kalkune/issues/55), [#56](https://github.com/edgarMeinart/Kalkune/issues/56), [#57](https://github.com/edgarMeinart/Kalkune/issues/57), [#58](https://github.com/edgarMeinart/Kalkune/issues/58).

## What changes for the player

| Case | Before | Now |
| --- | --- | --- |
| The loadout, the arms dealer and the wheels in a window that is smaller than 1080 px in height | letters of 7 px in a window 700 px wide, 12 px at 1280 × 720 | 13 px and 18 px |
| Talks, quests, votes, lines and the newspaper | ignore the option "HUD size" and are tiny in a small window | have the size of the HUD |
| Letters in a small window | made too small and then stretched | sharp |
| The large map in the first seconds of the game | black squares | the map is there |
| The text of the loading page | "Building the world…" until the end | "Preparing the graphics… 52%" while the shaders compile |
| The host refuses `loader.js` or `index.js` | an empty page | the page asks 7 times, then it says to load it again |
| Play without a name | the line "Enter your name" | also the plate of the name shakes |
| Enter in the field after Esc | nothing | the same as in the field with a cursor |
| The signal rocket of a call for help | a small, dark red point | as wide and bright as in the old game |
| The signs at the roads | dry in rain, without the light of the lamps | as all other things (no road shows a sign today) |
| Switches of the menu, the bar of the loading and the meter | jump | move, as in the old game |

## Causes

- **Small letters.** The canvas of the game has 1080 px in the height of each window. The old pages count in px of the page. `Stage.fit_page` gives a page this size. When the window is less wide than 960 px (dealer: 1200 px), the letters are smaller, so that all fits.
- **Letters that are not sharp.** The engine makes the letters for the canvas and does not know that a page is drawn larger. `Stage.sharpen` tells it the size of the page that shows.
- **Black squares.** The map asked for its tiles only when the minimap or the map was drawn. The 20 tiles of the whole territory now come behind the loading page, the nearest first.
- **Text of the loading page.** The menu wrote the state of the download in each frame, also after the download.
- **Scripts of the page.** `loader.js` asks again for each file, but nobody asked again for `loader.js`.
- **Rocket.** The picture has sRGB numbers, and the light was added without the correction that the other lights have (`to_srgb_step`).

## Checks

- Tests of the modules `people` (69), `weapons` (1035), `interface` (225), `map` (1503), `menu` (55), `vehicles` (192), `folk` (47): all passed. New: the letters and the borders of the loadout and of the dealer at 700 × 900, 1280 × 720 and 1920 × 1080, and Enter in a field without its cursor.
- Web build in Chromium on Linux, a private local server of protocol 17. The console has no script error.
- A server that answers 503 three times for `loader.js` and for `index.js`: the first page opens. A server that always answers 503: after 7 tries the page shows "loader.js did not load. Reload the page (F5)."
- The first page without a name, on a first visit, on a return visit and in windows of 1280, 800 and 700 px: Enter and a click on Play show "Enter your name", as in the old game. A page that says nothing did not occur, except after Esc.

### A siege with the real health of the zombies

The same script played both games against the same server. It stands in the yard, turns to the nearest zombie within 35 m and fires bursts of the AK at the chest. Only the pauses between the waves were shorter.

| | Old game | This game |
| --- | --- | --- |
| Wave 1, 13 zombies | won in 75 s | won in 155 s |
| Wave 2, 18 zombies | won in 147 s | won in 87 s |
| Both waves | 222 s | 242 s |
| Deaths, damage taken | 0, 0 | 0, 9 |

One run each, so the times of one wave say little. Waves 3 to 10 with the real health were not played.

### The bodies beside the old game

All 17 looks at the same place, at noon. Shape, pose, colours and size agree. The clothes are sharper here, because the textures have an anisotropic filter.

## Not changed

- **Long frames of the loading.** A first visit has 17 to 19 frames over 0.5 s (longest 1.4 to 2.6 s) on this computer, the old game 4 (longest 1.0 s). The page is ready after 34 to 38 s, the old one after 46 s. Each long frame is one call that waits for the driver, which compiles the shaders: `texSubImage3D`, `readPixels`, `checkFramebufferStatus`. Without `checkFramebufferStatus` (5.7 s of waiting) the number stays the same: the wait goes to the next call. Fewer shaders at one time give fewer long frames and 4 to 5 s more ([live-times](2026-12-27-live-times.md)).
- **`index.html`.** The browser asks for it before any script of the page runs.

## Pictures

Left before, right now.

The loadout, 700 × 900:
![](img/2026-12-28-boxes-life/kit.webp)

The loadout, 1280 × 720:
![](img/2026-12-28-boxes-life/kit-1280.webp)

The dealer, 700 × 900:
![](img/2026-12-28-boxes-life/shop.webp)

A talk, 700 × 900:
![](img/2026-12-28-boxes-life/talk.webp)

The loading page:
![](img/2026-12-28-boxes-life/loading.webp)

The signal rocket at night and by day: the old game, before, now:
![](img/2026-12-28-boxes-life/rocket.webp)

The bodies of the dead: above the old game, below this game:
![](img/2026-12-28-boxes-life/bodies.webp)

## Files

`game/shell.html`, `game/export_presets.cfg`, `game/menu/`, `game/map/`, `game/people/`, `game/weapons/inventory.gd`, `game/weapons/wheel.gd`, `game/vehicles/seat_wheel.gd`, `game/folk/`. Tests: `game/tests/test_interface.gd`, `game/tests/test_people.gd`, `game/tests/test_weapons.gd`.
