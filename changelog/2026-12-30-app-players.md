# The app can join other players

Date: 2026-12-30. Issue: [277](https://github.com/edgarMeinart/Kalkune/issues/277), part 2. Pull request: [292](https://github.com/edgarMeinart/Kalkune/pull/292). Server: [kalkune-16-server 72](https://github.com/edgarMeinart/kalkune-16-server/pull/72).

The owner decided on 2026-12-30 that the app for the Mac may join the server of the players. This change makes the app able to do it. **The app is still alone on the server of the players**: a gate stays shut until the app and a browser played 30 minutes together in a test room. That test is for the owner.

## What changes

- **The rule** (`AGENTS.md`, section 2, no. 12). Only the published page and the app of the owner join the players. The app of the owner is a build of `mac-app.yml` from `main` of this repository: `tools/app.sh` writes the run, the branch and the repository into `version.json` of the app, and `AppUpdate.is_official` reads them. A build of a developer, of a branch or of a fork, a test and the CI stay alone as before. A run of a workflow stays alone too (`in_check`: GitHub sets `CI` and `GITHUB_ACTIONS`), and the check "The app starts" of `mac-app.yml` fails without the line `net: alone`.
- **The gate.** `APP_PLAYS` in `game/net/net.gd` is `false`. With it shut, the app of the owner joins only a test room (`open Kalkune.app --args -- room=<name>`, as `?room=<name>` of the page) or a server on the same computer (`KALKUNE_SERVER`).
- **The name of the app.** The app sends the `Origin` `app://io.github.edgarmeinart.kalkune` (`NetLink.APP`). Before, each game without a page said that it is the page of a developer, `http://127.0.0.1:5173`. The editor and the tests still say that. The server needs the pull request above: without it the app gets HTTP 403.
- **An old app.** When the server has another protocol, it answers `stale`. The app then says "Your version of the game is old. Download the new version." (English, Latvian, Russian) and opens the page of the newest build in the browser, or the list of the builds (`AppUpdate.get_newest`). The page keeps its text "Reload the page". The protocol and the server did not change for this: `join.v` and `stale` were there.
- **The link lives on a thread** (`Wire` in `game/net/link.gd`), as the link of the page lives in a worker. It sends the ping each 2 s, reads what comes and keeps it until the game takes it. Of a game that stood still it drops the poses that are older than 3 s, as `web/src/link.js` does. The round trip is measured on the thread, so a long frame does not make it longer.
- **The thread speaks the WebSocket protocol itself.** `WebSocketPeer` of Godot drops all that came in the same moment as the end of the link. The server ends the link straight after `stale`, `full` and `noroom`, so a game without a page never read why it was refused: it said "No connection to the server". The old test did not see this, because its server did not end the link.
- **A hidden window.** The engine does not draw a window that is minimized, but it goes on with `_process`: there is no low-processor mode and no pause. A test holds this. The app has `NSAppSleepDisabled` in its `Info.plist`, so macOS does not put a hidden app to sleep (App Nap).
- **A game without a page takes its parameters after `--`** also in the editor: `godot --path game -- join=Anna room=r7`. Before, only an exported app did.

![The menu of an old app](img/2026-12-30-app-players/stale.webp)

The menu after a server with the next protocol refused the game (then 18 against 19), in a window on this Linux computer.

## How the gate opens

1. Merge and deploy the pull request of the server (the name of the app in `K16_ORIGINS`).
2. Build the app from `main`: `gh workflow run mac-app.yml`.
3. Open a test room on the server (its admin API, README of the server). Start the app with `open Kalkune.app --args -- room=<id>` and the page with `?room=<id>`. Both show the red word TEST.
4. Play 30 minutes together. Both see each other, and zombies, cars, doors and holes are at the same places. Neither loses its link. Hide the window of the app for some minutes while it has zombies.
5. A pull request sets `APP_PLAYS` to `true`, changes the first line of `test_only_the_app_of_the_owner_joins_the_players`, and takes the line out of "Known limits" of `changelog/2026-12-29-mac-app.md`.

## Why a thread: a measurement

`godot --path game` in a window (NVIDIA GeForce RTX 4060, OpenGL 3.3, a compositor without a display), first start without a cache of shaders, `main` of 2026-12-30, while other work ran on the computer:

| Run | Stage `shaders` of the load | Longest frame before `welcome` | The frame in which `welcome` came | Longest frame in the next 20 s |
| --- | --- | --- | --- | --- |
| 1 | 201.1 s | 158.4 s | 6.9 s | 2.5 s (the run ended after 11 s) |
| 2 | 240.9 s | 137.5 s | 9.7 s | 7.3 s |
| 3 | 191.9 s | 150.4 s | 20.2 s | 2.1 s |
| 4 | 199.0 s | 109.8 s | 6.8 s | 0.6 s |
| 5 | 190.4 s | 153.9 s | 5.8 s | 0.6 s |

The server ends a silent link after 30 s. The link opens only after the load (`settled()`), but the frame in which `welcome` came had 6 to 20 s, a later one 7 s, and a frame of more than 10 s before `join` costs the link (the server waits 10 s for `join`). So no proof is possible that no frame comes near 30 s. The thread makes the link independent of the frames.

## Checks

All on this Linux computer. Nothing was linked to the server of the players.

### Two games and the Rust server of this computer

`tools/app_play.mjs --server ../kalkune-16-server-apporigin --newer /tmp/k16-server-next`, after the merge of `main` with protocol 19. Anna, Boris and Dana are `godot --headless --path game --script res://tests/app_play.gd`. Boris only watches: the server gives the zombies to the nearest living player, and a spectator gets none, so all are Anna's. The second server is the same code with `PROTO` 20; it is a file for this test only and in no pull request.

```
   0.0 s  ok    a server of this computer at 127.0.0.1:8941
   8.9 s  ok    Anna gets `welcome`: player 1, origin http://127.0.0.1:5173
  18.6 s  ok    Boris (a spectator) and Dana get `welcome`: 3 and 2, 10 s after Anna
  30.9 s  ok    Dana is gone before the window of Anna goes away
 169.3 s  ok    Anna and Dana see each other
 169.3 s  ok    Boris sees Anna in each of 136 s; nobody sees a spectator
 169.3 s  ok    the window of Anna is away for 17 s (mode 1: 1 = minimized), nothing is drawn
 169.3 s  ok    in this time she has 17 to 22 zombies and 1 car of the server
 169.3 s  ok    her game goes on: 145 to 146 frames in each second, the middle one 145 (the engine waits 6.9 ms after a frame that it does not draw; the server has 30 ticks)
 169.3 s  ok    Boris sees her zombies walk in 17 of 17 s: 461 m together
 169.3 s  ok    Boris sees her car jump in 17 of 17 s: 13.6 m
 169.3 s  ok    the thread of her game stood still for 40.0 s
 169.3 s  ok    her link lives after it: 25 s more with the link, ping 1.1 ms
 169.3 s  ok    and she moves her zombies again: 14
 169.3 s  ok    Boris has her in his list in all 38 s of it: the server did not end her link
 169.3 s  ok    her zombies and her car stand for Boris in this time and go on after it: 321 m and 8.1 m in 10 s
 169.3 s  ok    Anna: no error of the engine or of a script
 169.3 s  ok    Boris: no error of the engine or of a script
 169.3 s  ok    Dana: no error of the engine or of a script
 169.5 s  ok    a server with the next protocol at 127.0.0.1:8942
 179.3 s  ok    the game of today is refused and does not join: {"at":179.24618955500003,"closed":"net.staleApp","text":"Your version of the game is old. Download the new version.","mode":"menu","id":0,"link":false}
 179.3 s  ok    it says: Your version of the game is old. Download the new version.
 179.8 s  all right
```

With `--window /tmp/k16-wl/win.sh`: Anna and Carl have a real window in a compositor without a display (cage 0.3.1), and the window of Anna is minimized for 20 s. This run is from the hour before `main` got protocol 19 (the game 18, the second server 19), with the tool as it was then: Boris was a second player, and the server gave him the zombies of Anna while her game stood still. It was not run again in a window after the merge.

```
   0.0 s  ok    a server of this computer at 127.0.0.1:8941
 217.3 s  ok    Anna gets `welcome`: player 1, origin http://127.0.0.1:5173
 226.3 s  ok    Boris gets `welcome`: player 2, 9 s after Anna
 226.3 s  ok    Boris is there before the window of Anna goes away
 361.9 s  ok    each one sees the other
 361.9 s  ok    the window of Anna is away for 17 s (mode 1: 1 = minimized), nothing is drawn
 361.9 s  ok    in this time she has 20 to 26 zombies and 1 car of the server
 361.9 s  ok    her game goes on: 145 to 145 frames in each second, the middle one 145 (the engine waits 6.9 ms after a frame that it does not draw; the server has 30 ticks)
 361.9 s  ok    Boris sees her zombies walk in 17 of 17 s: 630 m together, he moves 0 himself
 361.9 s  ok    Boris sees her car jump in 17 of 17 s: 13.8 m
 361.9 s  ok    the thread of her game stood still for 40.0 s
 361.9 s  ok    her link lives after it: 25 s more with the link, ping 1.1 ms
 361.9 s  ok    and she has Boris and the zombies again, and they walk for her
 361.9 s  ok    Boris has her in his list in all 38 s of it: the server did not end her link
 361.9 s        the server gives the zombies of a game that stands still to another one: Boris moves up to 16 of them in this time
 361.9 s  ok    her car stands for Boris in this time and jumps again after it: 8.0 m in 10 s
 361.9 s  ok    Anna: no error of the engine or of a script
 361.9 s  ok    Boris: no error of the engine or of a script
 362.1 s  ok    a server with the next protocol at 127.0.0.1:8942
 562.3 s  ok    the game of today is refused and does not join: {"at":562.2447809729999,"closed":"net.staleApp","text":"Your version of the game is old. Download the new version.","mode":"menu","id":0,"link":false}
 562.3 s  ok    it says: Your version of the game is old. Download the new version.
 563.6 s  all right
```

In a window the errors of the engine go to the log of the compositor, so the two lines "no error" of that run count only for Boris.

### The app as an exported build

The preset of the app exported for Linux (`--export-release`, the files of the app beside it), headless. `players.invalid` stands for a server of players: the name cannot be resolved, so nothing can reach a real server.

| `version.json` | Parameters and environment | Line of the app |
| --- | --- | --- |
| none (a build of a developer) | `server=wss://players.invalid/ws` | `net: alone` |
| run, `main`, `edgarMeinart/Kalkune` | the same | `net: alone` (the gate is shut) |
| the same | `room=r1` | `net: the server players.invalid` |
| the same | `room=r1`, `CI=true` | `net: alone` |
| the same | `room=r1`, `GITHUB_ACTIONS=true` | `net: alone` |
| run, `feat/app-players`, `edgarMeinart/Kalkune` | `room=r1` | `net: alone` |
| run, `main`, `somebody/Kalkune` | `room=r1` | `net: alone` |

- The exported app joins a server of this computer that takes only `https://edgarmeinart.github.io` and `app://io.github.edgarmeinart.kalkune`: `/healthz` says `players=1`. The editor gets `HTTP 403` from that server, because it says that it is the page of a developer.
- The exported app against the server with the next protocol (then 19 against 18): `WARNING: net: the server has protocol 19.0, this page 18`, then it starts the browser (a stand-in for `xdg-open` wrote down the address): `https://github.com/edgarMeinart/Kalkune/actions/workflows/mac-app.yml?query=branch%3Amain`. GitHub named no newer build at that moment.
- The preset `macOS` exported on Linux: `Info.plist` has `<key>NSAppSleepDisabled</key><true/>`.

### Tests

- `godot --headless --path game --script res://tests/run.gd -- net`: 176 passed, 0 failed. New: a developer build, a test and a workflow run open no socket to the address of the players (a link that only writes down what it was asked for), and the gate constant is off; the mark of a build; the link lives while the game stands still for 4 times the patience of a strict server on another thread (1 s there, 30 s on the server of the players), and the same server ends a link without pings; the link through TLS with a certificate of the test; the frames of the protocol (lengths of 7, 16 and 64 bits, a message in pieces, a frame in pieces, the mask); the `Origin` of the app and of the editor; `stale` and `full` are read when the server ends the link at once; no low-processor mode, no pause, the key of App Nap.
- `app_update`: 9 passed. `menu`: 216 passed.
- The server (pull request 72, after the merge of its `main`): `cargo test --locked`, 949 passed, 0 failed, 22 ignored.

## Changed files

- `game/net/link.gd`: `Wire`, the thread with the WebSocket protocol; `origin`, `tls`, `ping_each`.
- `game/net/net.gd`: `is_alone`, `official`, `APP_PLAYS`, `in_check`, `page_of`, `newer`, the line `net: alone`, `net.staleApp`.
- `game/core/app_update.gd`: `build`, `is_official`, `get_newest`.
- `game/menu/lang/menu.json`: `net.staleApp` in three languages.
- `game/export_presets.cfg`: `NSAppSleepDisabled`.
- `tools/app.sh`, `.github/workflows/mac-app.yml`: the mark of the build, the check stays alone.
- `tools/app_play.mjs`, `game/tests/app_play.gd`: two games without a page on a server of this computer.
- `game/tests/test_net.gd`, `AGENTS.md` (section 2, no. 2, 12, 14), `docs/modules.md`, `changelog/2026-12-29-mac-app.md`.

## Known limits

- **Not done, for the owner:** the app and a browser 30 minutes together in a test room. Until then the gate is shut.
- Nothing was tested on a Mac. That a hidden window does not stop the game is measured on Linux only (a minimized window: the engine draws nothing and makes 145 frames in a second; in a run while other work loaded the computer, 29 to 145). `NSAppSleepDisabled` is in the `Info.plist`, but what macOS does with a hidden app that has this key was not seen.
- `wss` was tested with a certificate of the test on this computer, not against the server of the players.
- The thread of the link makes the link live. It does not move zombies: while the thread of the game stands still, the zombies of this player stand too. The server gives them to another living player then, as it does for a page (seen in the run with a window: Boris moves them).
- The game sends `join` from its own thread. A frame of more than 10 s between the opening of the link and `join` costs this link, and the game joins once again by itself, as the page does.
- The mark of a build is no secret and no proof: who makes his own build can write `version.json`, and each program can send each `Origin`. The mark keeps builds of developers and tests away from the players by accident, as `PUBLISHED` does for the page.
