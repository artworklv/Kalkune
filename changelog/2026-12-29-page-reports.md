# Reports of the page, and test rooms

Date: 2026-12-29. Pull request: not open yet.

## Reports

A fault on the computer of a player left no trace. Now the page sends the message `clog` to the server:

`{"t": "clog", "k": "error" | "warn" | "perf" | "load", "m": text, "n": count}`

- `error` and `warn`: what the engine and the scripts of the page report. Also files that did not load, the lost context of the graphics, and the end of the link with its code.
- `perf`: each 60 s in the game. Frames in a second, the part of late frames, the size of the picture, zombies in the view, memory.
- `load`: once. The seconds from the choice to the game, the version of the page and the browser.

The page sends at most one message in 5 s and 40 in a visit. Equal texts go as one with their number. A text that went out waits 60 s before it goes again, then twice as long. The last 15 messages are not for `perf`. Texts have no addresses, no queries and no long secrets.

An older server ends the link at an unknown event. So the page sends reports only when `welcome` has `"clog": true`.

**Limit:** the release build of Godot does not have the errors of the script machine. Examples are a call on nothing and an index past the end. Such an error stays silent in the published page. Only `tools/build.sh --debug` shows it.

## Test rooms

With `?room=<id>` in the address, the page sends `room` in `join` and shows a red "TEST" at the left side, also over the menu.

- The player is a guest there. The page sends no token and no code word.
- The page writes nothing to the storage of the browser. Changes stay in the memory of the page.
- `welcome` must have the same `room`. Without it the page leaves at once, because a server without rooms puts him among the players.
- `{"t": "noroom"}` = the room is closed. The page goes back to the menu and says so.
- When no server answers, the page goes back to the menu and does not play alone.

## Test

Suite `net` and `web/test/faults.test.mjs`, `web/test/link.test.mjs`. Nobody looked at it in a browser yet.
