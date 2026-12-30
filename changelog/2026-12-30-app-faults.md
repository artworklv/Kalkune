# The app tells the server its faults and its speed

Date: 2026-12-30. Issue: [277](https://github.com/edgarMeinart/Kalkune/issues/277), part 5. Pull request: [293](https://github.com/edgarMeinart/Kalkune/pull/293). It stands on the pull request of part 2 ([292](https://github.com/edgarMeinart/Kalkune/pull/292)).

The page tells the server its errors, its warnings, its speed in each minute and once its load (the message `clog`), so that a fault of a player is found without him. In the app nothing went out. Now the app sends the same message with the same limits.

## What changes

- `game/net/faults.gd` (`Faults`) does for a game without a page what `web/src/faults.js` does for the page: one message in 5 s at most, 40 in a visit, equal texts as one with their number, a text that went out waits a minute before it goes again and then twice as long, and the last 15 messages are not for the speed.
- The same cleaning (`Faults.clean`): no address of a host, no query of an address, no number of a host, no word of 32 or more letters and digits (a token), at most 300 letters.
- The load line of the app says what it is, where the page names the browser: `… version=947aedd77b4f on app run 52617138586 / macOS 15.2 / Apple M2, 4.1 Metal - 89.3`. That is the commit and the run of the build (`tools/app.sh` writes the commit into `version.json` too), the system and the graphics card with its driver. A build of a developer says `version=dev on app / Linux / …`.
- Only through a link: nothing goes out before `welcome.clog` of the server says that it knows the message, and nothing after the link ended. A report that came without a link waits for the next one, as in the page.
- The page is as before: `web/src/faults.js` did not change.

## The two files are twins

A rule lives in JavaScript for the page and in GDScript for the app. `web/test/faults.cases.json` has the cases that both must pass: 19 texts with their cleaned form, and 6 plays (what is noted when, what goes out when). The answers in the file are those of the page. `web/test/faults.test.mjs` and `game/tests/test_faults.gd` run the same cases with a clock of the test.

One difference stays: the page cuts a text after 300 units of UTF-16 and can cut a letter outside of the first plane (an emoji) in two. The app leaves such a letter out.

## Checks

On this Linux computer.

- `godot --headless --path game --script res://tests/run.gd -- faults`: 42 passed, 0 failed. The 19 texts are cleaned as the page cleans them, also with Cyrillic letters, the spaces of JavaScript and digits of other scripts. The 6 plays give the same messages at the same times: 1, 3, 27, 40, 1 and 29 messages. In each play two messages are 5 s apart or more, and none has more than 40. The 6 plays (1 h 29 min of game time in steps of 100 ms, 48 732 notes) need 270 ms. The words of the app: its version, its run, the system, the card.
- `… -- net`: 185 passed, 0 failed. New: without a link nothing goes out and the report waits; a server that does not know `clog` gets nothing; a server that knows it gets the load first, with `version=dev on app / Linux`; the warning that waited goes out 5 s later and not before; after the link nothing more.
- `bun test test/faults.test.mjs`: 9 pass (8 before), 86 checks.
- The Rust server of this computer with an event log (`K16_DATA_DIR`), and `godot --headless --path game --script res://tests/app_play.gd -- join=Anna`. The log of the server has:

```
2026-12-30 02:52:50.990 | INFO | CLIENT    | player=Anna#1 | what=load | n=1 | text="play=8.7 s file=0.0 site=2.7 modules=4.4(plants 0.9 destruction 0.7 territory 0.7) shaders=0.4 calm=1.1 join=0.0 version=dev on app / Linux / no card"
```

A headless game has no graphics card, so the line says `no card`. With a window the words come from `RenderingServer.get_video_adapter_name()` and `get_video_adapter_api_version()`; that line was not read in a window in this change.

No screenshots: the change is not visible.

## Changed files

- `game/net/faults.gd`: new.
- `game/net/report.gd`: `faults`, `app_of`, `app_words`.
- `game/net/net.gd`: `_send_report`.
- `tools/app.sh`, `game/core/app_update.gd`: the commit in `version.json`.
- `web/test/faults.cases.json`, `web/test/faults.test.mjs`, `game/tests/test_faults.gd`, `game/tests/test_net.gd`.
- `docs/modules.md`, `tools/suites.mjs` (the suite `net` needs 27 s now).

## Known limits

- The app is alone on the server of the players until the owner's test (part 2), so no report of an app reaches that server yet. A test room and a server on the same computer get them.
- The page also tells the errors of its scripts, of files that did not load and of a lost graphics context (`listen` in `faults.js`, `loader.js`). The app tells what the engine tells: `push_error`, `push_warning` and the checks inside the engine. A release build does not tell the errors of the script machine itself, as in the page.
- The page sends through the worker of the link, also when its engine stopped. The app sends from the thread of the game: the last fault of a game that hangs does not go out.
- The speed line of the page has the heap of JavaScript; the app has none.
- The words for the graphics card were not read from a real card: the checks ran headless (`no card`).
- Nothing was run on a Mac: the words for the system and the card there (`macOS 15.2`, `Apple M2, 4.1 Metal - 89.3`) are an example of the test, not a reading.
