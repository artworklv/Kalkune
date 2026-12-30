# Who leaves the game stays on the map for 10 seconds

Date: 2026-12-30. Pull request: [#301](https://github.com/edgarMeinart/Kalkune/pull/301). The server has its own entry in `kalkune-16-server` ([#76](https://github.com/edgarMeinart/kalkune-16-server/pull/76)). The guide is from [#225](https://github.com/edgarMeinart/Kalkune/issues/225).

## What changes for the player

| Subject | Before | Now |
| --- | --- | --- |
| A player closes the page or loses the link | His body went away at once: nobody could hurt him any more | His body stands at its last place for 10 s more. The dead and the players can hurt and kill it |
| What the others see | Nothing | The words "left: 10 s" above his name. The seconds count down |
| A new player | Nobody told him the rule | The card "Leave in a quiet place" of the guide |

Nobody escapes a fight when he leaves.

### The card

![The card "Leave in a quiet place"](img/2026-12-30-leave-body/card.webp)

- It comes when he is on foot, plays for 2 min or more, and a zombie that is awake is within 40 m. As each card in a fight, it waits for the first 8 s of the fight.
- It has the last right to the screen: each card of a thing to do comes before it.
- It shows the key Esc, which opens the pause. Nobody can change this key.
- The card tells a rule, and there is nothing to do. So he knows it when it showed for its full 9 s. Then it has its hook in the page "Guide" and never comes again. When it goes before its time (he dies, the link breaks), it comes one more time, 3 min later. As each card, it comes at most two times.
- Who is not new gets it too: the rule is new for all.

## How it works

- The server sends the new event `linger {id, s}` to all pages, and later `kill` (if the body dies) and always `left`. The number of the protocol does not change. A page with a server that does not send `linger` works as before.
- `game/players/players.gd`: `linger` gives the remote player a `Label3D` above his name (`RemotePlayer.gone`), made as the labels of the name and the title. The seconds come from the clock of the page, and the text changes only one time in a second. `left` and his death remove it. A player without the mark costs one comparison in a frame, and no label is made for him.
- The body is a remote player as before: the snapshots move it, and the code of the hits did not change.
- `game/guide/guide.gd`: the card `leave` is the 20th row of `Guide.CARDS` and the last one of `ORDER`. The new field `told` says that a card only tells a rule. A String in `keys` that is in `Binds.FIXED` shows as a key cap.
- `game/guide/guide_watch.gd`: the condition (`LEAVE` = 120 s, `AWAKE` = 40 m). `game/people/first_steps.gd` stores a `told` card when its time ends.
- The words: `guide.leave` and `guide.leave.text` in `game/menu/lang/guide.json`, `hud.gone` in `game/menu/lang/hud.json`, in English, Latvian and Russian.

Files: `game/guide/guide.gd`, `game/guide/guide_watch.gd`, `game/people/first_steps.gd`, `game/players/players.gd`, `game/players/remote_player.gd`, `game/menu/lang/guide.json`, `game/menu/lang/hud.json`, `data/ui/guide.webp`, `game/tests/test_guide.gd`, `game/tests/test_players.gd`, `docs/modules.md`.

## The picture

The image generator of Codex (`codex exec`, model `gpt-6.2-sol`) made it on 2026-12-30 with one call. The references were the picture of the main menu and six cards of the guide. The picture above is the result, 8 times larger.

- A part of 1152 × 653 pixels of the result (the soldier and the two zombies) got the size of 120 × 68 pixels.
- Each pixel got the nearest colour of the palette of the other 19 pictures. These 19 pictures did not change.
- `data/ui/guide.webp`: 600 × 272 pixels, lossless, 71 584 bytes (before: 71 414), 63 colours (before: 64, one of them was only in the empty cell).

## Checks

- `test_guide.gd`, new test `test_who_leaves_in_a_fight_hears_the_rule_of_the_body`: the card does not come before 2 min, without a zombie within 40 m or in a car. It comes after the first 8 s of a fight, a second time 3 min later, and never after he read it. The tests of the page and of the pictures now also look at the cap "Esc", the hook, the 20 pictures and the palette of at most 64 colours. All cards, with the new one, have a place on the HUD in 3 languages, 5 window sizes and 4 sizes of the HUD. The suite: 288 passed, 0 failed.
- `test_players.gd`, new test `test_who_leaves_stands_for_some_seconds`: `linger` for a number that nobody has does nothing. For a player it puts "left: 10 s" above his name, a shot still hits the body, the mark counts down to 0 and not below, and it speaks the language of now. `left` removes the body and the mark, a death removes the mark. The suite: 1178 passed, 0 failed.
- `tools/check.sh` on the test computer: green. All 76 suites of the game passed, and the 196 tests of the worker too. A first run with 4 suites at a time had 3 red suites that measure time (`app_start`, `probe`, `doors`); each of them passed alone and in the second run with 3 at a time.

## Known limits

- No run in a browser with the new server yet: only the tests looked at the mark and at the card. So there is no screenshot of the mark in the game.
- A page that joins while a body stands gets no `linger` for it: it sees a player who stands still, without the mark, until `left`.
- The card says "10 s". If the server changes this time, the text of the card must change too. The mark takes its seconds from the event.
- The clock of the page counts the seconds. With a slow link the mark can show 0 s for a moment before `left` comes.
- The Latvian and Russian texts are drafts. A native speaker must read them.
