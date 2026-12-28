# The first five minutes, the war report, two missions at one time

Date: 2026-12-28. Pull request: [#PR](https://github.com/edgarMeinart/Kalkune/pull/PR). Issues [#100](https://github.com/edgarMeinart/Kalkune/issues/100), [#101](https://github.com/edgarMeinart/Kalkune/issues/101) and [#102](https://github.com/edgarMeinart/Kalkune/issues/102), part of [#91](https://github.com/edgarMeinart/Kalkune/issues/91). The server part is on the branch `feat/missions` of the server repository.

## What changes for the player

| Subject | Before | Now |
| --- | --- | --- |
| Start | no word about the goal | "Hold Kalkūni", "Take the land back", one time |
| Help for a new player | none | six short lines, only for who needs them |
| Newspaper | 16 s, also while nobody looks | the war report: it slides in for 12 s and waits for a hidden tab, a menu and the map |
| First call for help | a card only when it is one of the two nearest missions | always a card, and the first mark after the wounded survivors |
| Settings, page Screen | | the option "Hints", on at the start |

### The six lines

A line shows for 5 s, one time. It never shows after the player did the action himself. A line that shows for less than 2 s, because he dies or a zombie comes, can come again.

| Line | It shows when |
| --- | --- |
| Shoot them | he sees a zombie within 40 m and did not shoot for 6 s |
| Aim for the head | he hit 10 times and not one head |
| Reload | his magazine is empty for 3 s |
| Buy a gun | the second group is dead or gone, he has 800 Ls or more and no bought gun |
| Take a car | the goal is farther than 400 m and he walked for 15 s |
| Map | 60 s after the first call for help |

- "Buy a gun" also marks the nearest dealer in green for 60 s.
- The last three lines wait until no zombie is within 40 m, and they go when one comes.
- The title waits for the end of a siege, a raid or a fight.
- **Who is not new sees no title and no line.** Without stored hints, the page looks at the kills of the profile (5 or more) and at the purse of the first moment. A purse with a bought gun or not exactly 1000 Ls comes from an earlier visit.
- **In the rain** a zombie at 50 m or more is a grey spot in the fog. So the nearest zombie that no wall hides gets a red mark after 6 s without a shot, up to 60 m away. The mark stays over his head and does not hide him.

## How it works

- `game/people/first_steps.gd` has the lines and their rules. It reads only what the page knows already: zombies, `raid`, `quest`, `purse`, the gun, the car and the map. The protocol number stays 17.
- The server does not tell who is new. The browser keeps the lines that he saw and the actions that he did in `k16.hints`.
- The page shows at most two cards and three marks, as before. With two missions and a call for help, all three have a mark. The nearest own one and the nearest other one have the cards.
- `Quests.first` is the first call for help of a player. It takes the second card when two missions are nearer.
- The page did not have the step `choose` and the vote any more ([#99](https://github.com/edgarMeinart/Kalkune/issues/99)). It works with a server that sends `by`, `all` and `npcs`, and with one that does not.

## Files

`game/people/first_steps.gd` (new), `game/people/people.gd`, `game/people/quests.gd`, `game/people/quest_page.gd`, `game/hud/hud.gd` (`tip`), `game/hud/glyphs.json` (`click`), `game/menu/options.gd`, `game/menu/settings_page.gd`, `game/menu/lang/`, `game/tests/test_people.gd`, `docs/modules.md`.

## Checks

- New tests of the lines:
  - each line shows once, and not again after a new visit
  - no line comes after the own action, and none with the option off
  - a text has at most 8 words in each language
  - a zombie that hides or stands behind a wall gets no mark
  - the title waits for a siege, a zombie and a countdown
  - a line gives way to a zombie, and a line of less than 2 s comes again
  - a raid that the server calls off is no second group
  - a new link keeps what he lived through
  - a profile with 40 kills and a used purse get nothing
- New tests of the war report and the cards:
  - 12 s of the screen, a hidden tab, a menu, the map
  - two missions and a call for help in `welcome.quests`
  - the first call for help behind two nearer missions
  - a mission without `by` and `all`
- `tools/check.sh` after the merge of `origin/main` with #104 and the simulation of the war: exit 0, no test failed.
- **The first 5 min in the web build**, two times, each with an empty browser and a private server of `feat/missions`. The script turned the view. The mouse and the keys were real.

| Event | Game 1 | Game 2 |
| --- | --- | --- |
| Title | 0 s | 0 s |
| Three zombies dig out | 20 s | 20 s |
| "Shoot them" | 26 s | 26 s |
| "Aim for the head" | 93 s | not shown: he hit a head before |
| "Reload" | 109 s | not shown: the gun was never empty for 3 s |
| "Buy a gun" | 209 s | 128 s |
| Call for help | 180 s, 359 m | 180 s, 606 m |
| "Take a car" | not shown: the goal was nearer than 400 m | 200 s |
| "Map" | 240 s | 241 s |
| Killed zombies, deaths | 8, 1 | 8, 0 |

- In game 2 a mission came nearer than the call for help at 4:00. Both had a card.
- The mark in game 1 was one version older: it could show a zombie behind a house. Now a wall stops it.
- Rain, three zombies of the test 54 to 59 m away: the mark came after 6 s, the line at 40 m.
- War report: a player came back after more than 10 min to a server where a bot won a mission and a call for help. The paper had two lines of the server. It lost 0.0 s of its time while the tab was hidden for 15 s, and 0.0 s under a menu for 6 s.
- The page of this change on the server before #100 (it sends `npcs`): cards, marks and lines work, 0 faults of the scripts.
- One look at the rules with 24 zombies on the site: 0.017 ms (median of 200, without graphics), 4 times in a second.

## Known limits

- The Latvian and Russian texts are drafts. A native speaker must read them.
- An empty gun loads by itself. So "Reload" shows only when something stops this, for example a grenade.
- A guest is new again after a restart of the server, because his purse is only in its memory. The server thinks the same.
- If the link breaks while the war report shows, the paper goes. The server sends no second one within 10 min.
- Six persons who never saw the game did not play it yet.

## Pictures

The goal at the start.

![The goal](img/2026-12-28-first-steps/goal.webp)

The six lines in the game of a new player.

![Shoot them](img/2026-12-28-first-steps/shoot.webp)
![Aim for the head](img/2026-12-28-first-steps/head.webp)
![Reload](img/2026-12-28-first-steps/reload.webp)
![Buy a gun](img/2026-12-28-first-steps/buy.webp)
![Take a car](img/2026-12-28-first-steps/car.webp)
![Map](img/2026-12-28-first-steps/map.webp)

The countdown to the second group, and the first call for help has its card and its mark.

![The second group](img/2026-12-28-first-steps/raid.webp)
![The call for help](img/2026-12-28-first-steps/call.webp)

Rain, the nearest zombie 50 to 54 m away: before the mark and with it. The lower row shows the same place 2 times larger.

![Rain](img/2026-12-28-first-steps/rain.webp)

The war report for a player who comes back, with a real report of the server.

![The war report](img/2026-12-28-first-steps/report.webp)

Two missions and a call for help at 1920 × 1080 and at 1280 × 720: two cards, three marks. The missions are events of the test.

![1920 × 1080](img/2026-12-28-first-steps/three-1080.webp)
![1280 × 720](img/2026-12-28-first-steps/three-720.webp)

The same for a new player in 3 languages at 1280 × 720. The call for help has the second card, also when another mission is nearer.

![Three languages](img/2026-12-28-first-steps/languages.webp)

The lines in 3 languages, and the option.

![The lines](img/2026-12-28-first-steps/lines.webp)
![The option](img/2026-12-28-first-steps/option.webp)
