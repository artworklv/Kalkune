# The app keeps the profile

Date: 2026-12-30. Issue: [277](https://github.com/edgarMeinart/Kalkune/issues/277), part 3 "Profile". Pull request: [278](https://github.com/edgarMeinart/Kalkune/pull/278)

## What changes

The page keeps the name and the token of the server in `localStorage`. The app has no page, so the profile was gone after each end of the app. Now the app keeps it in a file.

- The file is `user://profile/profile.json`. On a Mac this is `~/Library/Application Support/Kalkune/profile/profile.json`.
- Only this user of the computer can read it: the directory has the mode 0700 and the file the mode 0600. The directory gets its mode before the file is made, and the file gets its mode before it gets its text. Thus no other user can read the token at any time.
- The file has the name, the token and the last numbers and title of the profile (the keys `k16.profile` and `k16.stats` of the page). The code word is never in it: it goes to the server once, as before.
- "Sign out", "forget" (the deletion of the profile on the server) and a token that the server does not know any more delete the file.
- A test room (`-- room=<name>`, `Prefs.apart`) does not read the file and does not change it, as a test room of the page does with `localStorage`.
- A run of the tests (`game/tests/run.gd`) has no file: it sets `Profile.file` to "".
- The page does not change: `OS.has_feature("web")` takes the same lines as before.

## Changed files

- `game/net/profile.gd`: `FILE`, `file`, `_in_file`, `_store`; `_init` reads the file.
- `game/tests/run.gd`: a run of the tests keeps no profile.
- `game/tests/test_profile.gd`: the new suite `profile`.
- `game/tests/test_fire.gd`: the ears of the test have `foley`. Without it the suite `fire` of `main` wrote 3 faults to the log (`Node::foley: Method not found`) and the check was red. After the repair: 56 passed, 0 failed, no fault.
- `docs/modules.md`, `docs/parity.md`, `changelog/2026-12-29-mac-app.md` (the known limit "The profile is not kept" is gone).

## Checks

All on the Linux computer of the development, Godot 4.7.2, headless. No macOS build was made.

- `godot --headless --path game --script res://tests/run.gd -- profile`: 25 passed, 0 failed, 1 s. It proves:
  - a new `Profile` reads the name, the token, the numbers and the title that the one before it wrote;
  - the mode of the file is 0600 and of its directory 0700, also after a new token;
  - the text of the file has the token and does not have the code word;
  - sign out, "forget" and an expired token delete the file, and the next start knows nobody;
  - a broken file is no profile, and no fault in the log;
  - in a test room the file stays byte for byte, also after a sign-in and a sign-out there;
  - in the run of the tests a sign-in writes no file and no directory.
- `… -- net`: 100 passed, 0 failed, 16 s; `… -- interface` (the menu shows the profile): 465 passed, 0 failed, 25 s. After the suite the directory of the user data has `prefs.json` and the log, and no profile.
- A run as the app does it, without the test runner, 4 processes one after the other with their own `XDG_DATA_HOME`: sign-in, start, sign-out, start. After the sign-in `stat` gives `700 profile` and `600 profile/profile.json`, and the file has no code word. The second process reads `on=true name=Anna title=Guard`. After the sign-out the directory is empty and the fourth process reads `on=false`. The same with `umask 000`: again 700 and 600.
- The 3 writes of a sign-in (token, numbers, name) need 0.2 ms together on this computer (`/tmp`, a disk in memory).

No screenshots: the change is not visible.

## Known limits

- The app is alone until part 2 of the issue is done: no server answers it, so it gets no token and the menu shows no profile. The file is written from the first sign-in at a server. Until then only the tests and a server on the computer of a developer (`KALKUNE_SERVER`) use it. A sign-in of the app at a real server was not tested here.
- Not checked on a Mac. The calls (`mkdir`, `chmod`, `open`) are the same on macOS and Linux. For the owner: after the first sign-in in the app, `ls -l ~/Library/Application\ Support/Kalkune/profile` must show `-rw-------`.
- Windows has no such modes: `set_unix_permissions` does nothing there. The directory of the user data is for this user only there by the rules of the system. There is no app for Windows.
- The token is plain text in the file, as it is in `localStorage` of the page. It is not in the keychain of macOS: Godot has no call for it. A program that runs as the same user can read it.
- The profile of the app and the profile of the browser are two sign-ins: the player types the code word once in the app.
- The empty directory `profile` stays after a sign-out.
