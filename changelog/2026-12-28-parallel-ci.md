# The tests and the web build run at the same time

Date: 2026-12-28. Pull request: [#167](https://github.com/edgarMeinart/Kalkune/pull/167).

## What changes

`.github/workflows/pages.yml`: the job `build` has two parts, `check` (`tools/models.mjs native`, `tools/check.sh`) and `build` (`tools/build.sh` and the uploads). `deploy` waits for both, so a page with a failed test does not go live. When one part fails, GitHub stops the other.

## Cause

The two steps ran one after the other. In [the run of pull request 152](https://github.com/edgarMeinart/Kalkune/actions/runs/52278856858) the tests took 396 s and the build 146 s, of 10 min 11 s in total.

## Checks

The run of this pull request: both parts passed, `check` in 406 s and `build` in 134 s. The whole run took 412 s, without `deploy`, which runs only on `main`.

No screenshots: the change is not visible.

## Known limits

- The tests are the longest part now. The next step would be to split them.
- Both parts prepare the engine and the models, so the sum of the computer time is a little larger.
