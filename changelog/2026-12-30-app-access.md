# The app hears the system: less motion and a screen reader

Date: 2026-12-30. Issue: [277](https://github.com/edgarMeinart/Kalkune/issues/277), part 7. Pull request: [279](https://github.com/edgarMeinart/Kalkune/pull/279)

In the page the browser says if the player wants less motion, and the page has an element that a screen reader reads. The app had neither: the first picture always swayed, the card of the guide always slid in, and a screen reader heard nothing.

## What changes

- `game/core/access.gd` (`Access`) is the one place that asks. `Access.less_motion()`: the page asks the browser as before (`prefers-reduced-motion`), a run without a page asks `DisplayServer.accessibility_should_reduce_animation()`. Only the answer 1 means less motion; 0 and −1 (the system does not say) leave the motion.
- The first picture (`game/menu/front.gd`) and the card of the guide (`game/guide/guide_card.gd`) call this function. With less motion the picture does not sway and its smoke and fire stand; the card does not slide in and its keys do not pulse.
- `Access.say(words)` (called by `Hud.say`): the page gives the words to its element `role="status"` as before. A run without a page writes them into one line `Said` of the window (`Control.accessibility_live` = polite, as `role="status"`). Nobody sees the line. The words are the same as in the page: the warning of a turret of another player and the words of a person of a mission.
- The page does exactly what it did: the two callers moved, the JavaScript did not change.

## What Godot 4.7.2 gives

- `accessibility_should_reduce_animation()` answers only on macOS and on Windows (class reference of 4.7.2, and `platform/macos/display_server_macos_base.mm`, `platform/windows/display_server_windows.cpp` of the tag `4.7.2-stable`). All other systems give −1. On the Mac it is the switch "Reduce motion" of the system settings.
- The screen reader goes through AccessKit. The project does not change the settings `accessibility/general/accessibility_driver` (`accesskit`) and `accessibility_support` (0 = on when a screen reader runs), and a new test fails if somebody switches them off. The export uses the official template: `godot_macos_release.universal` of `macos.zip` 4.7.2 contains `accesskit_macos-0.26.3` (looked at with `strings`).

## Changed files

- `game/core/access.gd` (new), `game/menu/front.gd`, `game/guide/guide_card.gd`, `game/hud/hud.gd`
- `game/tests/test_access.gd` (new), `docs/modules.md`

## Checks

- `godot --headless --path game --script res://tests/run.gd -- access`: 31 passed, 0 failed. With the answers 1, 0 and −1 of the system: the eye of the first picture after 2 s is at 0 or has moved, and the time of its smoke stands or runs; the card of the guide slides 0 px or more than 5 px and its keys pulse or not. `Hud.say` sets the text of the line, the line is polite, in the tree, not visible, and takes no click.
- The suites of the changed modules: guide 264 passed, interface 465 passed, menu 216 passed, 0 failed.
- This computer (Linux, Wayland, Godot 4.7.2 with a window, `--accessibility always`), read over AT-SPI with `python3` and `gi.repository.Atspi` (there is no `orca` and no `accerciser` here): the window `Kalkune (DEBUG)` has a child `label` with the name `The turret of Anna fires here`; each `Access.say` gave one event `object:announcement` with the words and the mode 1 (polite).
- The same run says `accessibility_should_reduce_animation()` = −1 on this computer, as the reference says for Linux. So the two answers of the system are tested with the value that the test gives (`Access.system`), not with a switch of this computer.

No screenshots: the change is not visible.

## Known limits

- Not tested with VoiceOver and not with "Reduce motion" of a Mac: only the owner can do it on his Mac. To test: switch on "Reduce motion", start the app, the first picture must stand still; start VoiceOver, let a turret of another player warn you or a person of a mission speak, VoiceOver must read the words.
- The app asks for less motion once, when the first picture and the card are made, as the page does. A change of the switch needs a new start of the app.
- The same words two times one after the other are read once: the line does not change.
- On Linux the system never asks for less motion (−1). The option "Less motion" of the settings of the game does not change and works on each system.
