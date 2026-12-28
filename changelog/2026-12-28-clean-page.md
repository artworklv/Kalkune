# The page without talks, votes and chores

Date: 2026-12-28. Pull request: [#PR](https://github.com/edgarMeinart/Kalkune/pull/PR). Issue [#99](https://github.com/edgarMeinart/Kalkune/issues/99), part of [#91](https://github.com/edgarMeinart/Kalkune/issues/91).

## What changes for the player

| Part of the screen | Before | Now |
| --- | --- | --- |
| Cards at the left | one for each event | at most 2: the nearest own mission and the nearest other one |
| Card of a mission of others | title and the full story | one line: title, distance, time |
| Card of the own mission | title, order, count, time | the same, and the story for the first 14 s |
| Marks in the view | one for each event and each wounded survivor | at most 3, the wounded survivors first |
| Take part in a mission | key J, or go near | go within 60 m of the goal |
| Talk, own words, vote, marks of hidden zombies | there | gone |
| People of the yard | six bodies | none |
| Words on the map and in the profile | Task, Quests done | Mission, Missions done |

Without an own mission the two nearest missions of others have the cards. The map shows all missions. A spectator sees no missions. The key J is free. A saved table of keys that has a changed J loads, and the other changed keys stay.

## How it works

- `Quests.shown(feet)` gives the missions in order: the nearest own one, the nearest other one, then the rest by distance. The page selects again each second and at each news of the server.
- The server decides who takes part. A bot walked to the goal of a mission on a local server of protocol 17 and did not send `qjoin`. It became a member at 60.0 m.
- The page ignores `npcs`, `talk` and `reveal` of a server that still has the people of the yard. It also works with a server that does not send them.
- A step that this page does not know shows its text and its mark. It has no use key.
- `person.gd` is gone. `folk/survivor.gd` can show a person without a gun who stands in the yard. Issue [#159](https://github.com/edgarMeinart/Kalkune/issues/159) can use it.

## Files

`game/people/` (`person.gd` removed), `game/core/occlusion.gd`, `game/zombies/zombies.gd` (`lurkers()` removed), `game/menu/binds.gd`, `game/menu/controls_page.gd`, `game/menu/lang/`, `docs/modules.md`, the tests of `people`, `folk` and `menu`.

## Checks

- Godot tests of `people`, `folk`, `menu`, `interface`, `zombies` and `ambush`: 646 passed, 0 failed.
- New tests of missions: a recorded signal mission from its start to its reward, five missions at one time, wounded survivors.
- New tests of players: a late player, a spectator, a saved table of keys with J. One more test shows a person without a gun.
- The scene `trip` in `game/tests/data/proto17.json` is a new recording of a signal mission. It has only the first two and the last two counts of each radio point.
- The cards at 1280 × 720 and 1920 × 1080 in 3 languages: no label is smaller than its text, and each card is in the picture.
- Time of the module `people` for a frame with five missions, without graphics: 27 µs before, 10 to 17 µs now. These are medians of 7 runs in 2 series on the test computer. The old number has no bodies of the people in it.
- Frame time and draw calls in the browser: Not measured.

## Known limits

- With the present server an event with a bomb cannot be won on this page, because the key for it is gone. Issue [#98](https://github.com/edgarMeinart/Kalkune/issues/98) removes this event from the server.
- A long order breaks into two lines on the own card. One line would cut it.
- A native speaker did not check the new Latvian and Russian words.

## Pictures

Not made yet.
