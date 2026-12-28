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
- `tools/check.sh` after the merge of `origin/main`: 4424 Godot tests and 112 tests of the workers passed, 0 failed.
- A game in the web build with a private server of protocol 17, with the real keys and the mouse. The script turned the view and fired the gun.
  - The dealer at the garages sold a Desert Eagle for 800 Ls.
  - A survivor fell. The key F, held for 4 s, lifted him.
  - The key F beside them made both survivors follow. They came to the yard of house 16, and the mission ended with +600 Ls. The player walked 127 m, and the script moved him over 12 obstacles.
  - In another run nobody helped the survivors any more, and the card showed the end of the lost mission.
- Frame time and draw calls in the browser: Not measured.

## Known limits

- With the present server an event with a bomb cannot be won on this page, because the key for it is gone. Issue [#98](https://github.com/edgarMeinart/Kalkune/issues/98) removes this event from the server.
- A long order breaks into two lines on the own card. One line would cut it.
- A native speaker did not check the new Latvian and Russian words.

## Pictures

The yard of house 16, before and after. Zinaida Petrovna stood beside the entrance.

![The yard before](img/2026-12-28-clean-page/yard-before.webp)
![The yard after](img/2026-12-28-clean-page/yard-after.webp)

Five missions at one time, one of them the own one, before and after. The missions are events of the test.

![The cards before](img/2026-12-28-clean-page/cards-before.webp)
![The cards after](img/2026-12-28-clean-page/cards-after.webp)

Five missions of others: two cards.

![Five missions of others](img/2026-12-28-clean-page/five-missions.webp)

A wounded survivor has the red mark beside three other goals.

![The wounded survivor](img/2026-12-28-clean-page/wounded.webp)

The own card in 3 languages at 1920 × 1080 and at 1280 × 720. The rows show the start, a card with a count, and the end.

![The languages at 1920 × 1080](img/2026-12-28-clean-page/languages-1080.webp)
![The languages at 1280 × 720](img/2026-12-28-clean-page/languages-720.webp)

The map with all missions, and the keys without J.

![The map](img/2026-12-28-clean-page/map.webp)
![The keys](img/2026-12-28-clean-page/keys.webp)

The game: the dealer, the lift, the way home, a won mission and a lost mission.

![The dealer](img/2026-12-28-clean-page/dealer.webp)
![The lift](img/2026-12-28-clean-page/lift.webp)
![The way home](img/2026-12-28-clean-page/lead.webp)
![A won mission](img/2026-12-28-clean-page/won.webp)
![A lost mission](img/2026-12-28-clean-page/lost.webp)
