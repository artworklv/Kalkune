# The made assault of the tool has the times of a server

Date: 2026-12-29. Pull request: [247](https://github.com/edgarMeinart/Kalkune/pull/247). Part of issue [48](https://github.com/edgarMeinart/Kalkune/issues/48).

## What changes

- For the developer only. The place `assault` of `tools/pipelines.mjs` ends red when the page writes a SCRIPT ERROR, also with `--memory`.

## Cause

The tool makes the events of a server. Without a server the page has no clock of one, so the time of each hole (`at`) and of each climb (`up`) was empty. A zombie that climbs then had no place in time, and the page read an empty list for it in each frame: 10,852 script errors in one run of a debug build. A release build says nothing about them, so nobody saw them before.

## Repair

- The tool gives the page a clock before the first event, as `tools/climbs.mjs` does.
- An event with a number that is not finite stops the tool.
- After a blast in a hole the event `burrow` with `closed` follows, as the server sends it. In the long run each blast has a new hole.
- A run with a release build says that it cannot see most script errors. `tools/build.sh --debug` makes a build that tells them.

## Measurement

`main` at 3471def, a debug build, no script error:

| Assault | Noon | Night |
| --- | --- | --- |
| C4 in the hand | 84 | 87 |
| The guns fire | 87 | 89 |
| 5 s after a blast | 85 | 87 |

The memory with `--memory 3`: 941 MB at the start, 1037 MB after 1, 2 and 3 minutes.

## Known limits

- The frame times on a Mac in [the page of the assault](2026-12-29-assault-pipelines.md) come from the old events. The errors were in both builds, before and after, so the comparison is fair. But the zombies did not climb there, and the times can be a little too high.
