# The mouse turns the view after each window

Date: 2026-12-28. Issue: [#180](https://github.com/edgarMeinart/Kalkune/issues/180).

## What changes for the player

- After the inventory closes, the mouse turns the view and the keys move the player at once. The same is true for the dealers.
- Esc closes the inventory. Before, only the key I and the button closed it.
- A browser can refuse the pointer for about a second after Esc. The game now asks again by itself for 2 s. After that, the next key or click takes the pointer. The menu does not open for this.
- A player who dies with a window open does not walk before the respawn.

## The cause

A window of a module tells the menu that it takes the mouse, and the player stands still. When the window closed, the menu asked the browser for the pointer and got it. But the menu woke the player only if a page of the menu was open. After a window, no page was open. Thus the player stayed still until Esc, the menu and Continue.

The map does not have this fault, because it keeps the pointer.

## Changed files

- `game/menu/menu.gd`: `give_back()` gives the game back at once. `_follow_mouse()` waits for the pointer and asks again.
- `game/weapons/inventory.gd`: the key Esc.
- `tools/mouse.mjs`: the test in the web build.
- `game/tests/test_interface.gd`, `game/tests/test_weapons.gd`: a death in a window, and Esc in the inventory.

## Checks

- `tools/mouse.mjs` in the web build with a local server: all 29 checks are good. The keys are real key events of the browser.
- The first run used the build before the change. After each window that closed, the mouse turned the view by 0 and the player walked 0 m.
- That run stopped before the dealers. In its first two cases the browser itself gave no pointer, because the test page had no focus. The walk of 0 m does not depend on the pointer.
- The two new tests fail on the old code: Esc in the inventory, and a death in a window.
- The tests of the changed files pass.

## Screenshots

The inventory is open, and the game after it closes:

![The inventory](img/2026-12-28-mouse-back/open.webp)
![The game after the inventory](img/2026-12-28-mouse-back/closed.webp)

The page of a dealer:

![A dealer](img/2026-12-28-mouse-back/dealer.webp)

## Known limits

- The test makes the refusal of the browser with a script. The real refusal after Esc was not tested by hand.
- The test ran only in Chromium on Linux.
- If the browser refuses for more than 2 s, the pointer stays visible until the next key or click. No text tells this.
