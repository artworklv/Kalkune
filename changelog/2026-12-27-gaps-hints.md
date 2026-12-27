# The pictograms of the hints, and the words in a talk

Date: 2026-12-27. Part of [#38](https://github.com/edgarMeinart/Kalkune/issues/38).

## What changes

- The hint at a person, at a lamp switch, at a stair panel, at a meter and at a curtain shows its pictogram again.
- A talk keeps the words that you type. Before, each message of the server about the people closed the text field, and the keys of the game stayed locked.
- A wounded survivor says his words of relief when he stands up, not at each message about him.
- A shot meter shows that it is broken and offers no key.

## Cause

- The hint asked for the picture `person`. `hud/glyphs.json` has no picture with this name.
- `QuestPage.draw_talk` made the whole talk again and did not open the text field again.
- The web build is a release build. In a release build a wrong key of a dictionary gives an empty value and no error. The tests used a HUD of their own, and that HUD accepts each name. For these 2 reasons our checks did not see the fault.

## What finds such a fault now

- `tools/build.sh --debug` makes a web build that writes each script error to the console.
- `tools/page.mjs` collects the errors of the page in `page.faults`, prints them, and gives the exit code 1.
- `Glyphs.texture` writes an error for an unknown name.
- `web/test/names.test.mjs` compares each name of a pictogram in the code with `hud/glyphs.json`.

## Files

`game/people/people.gd`, `game/people/quest_page.gd`, `game/folk/folk.gd`, `game/lamps/lamps.gd`, `game/lamps/curtains.gd`, `game/main.gd`, `game/hud/glyphs.gd`, `tools/build.sh`, `tools/page.mjs`.

## Checks

- Modules `people`, `folk`, `lamps`, `interface`: 511 tests passed, 0 failed. New tests: the words of the player stay in the text field when a message comes, and the relief voice comes one time.
- `bun test test/names.test.mjs`: each name of a pictogram exists.
