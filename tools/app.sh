#!/usr/bin/env bash
# The app for a Mac with an Apple chip: build/app/Kalkune.zip. Only on a Mac (codesign). Needs `tools/models.mjs pull` and `native`.
# Contents/Resources/kalkune has the directories of the checkout that a run without a page reads (game/core/helper.gd), with the
# library of the echo (native/k16sound.c, built here with the C compiler of the Mac), and Contents/MacOS/bun runs the workers.
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/app/Kalkune.app
rm -rf build/app && mkdir -p build/app
godot --headless --path game --import
godot --headless --path game --export-release macOS ../build/app/Kalkune.app
test -x $app/Contents/MacOS/Kalkune
# the templates have only a universal program, and Bun is for this chip alone
lipo $app/Contents/MacOS/Kalkune -thin arm64 -output $app/Contents/MacOS/Kalkune.arm64
mv $app/Contents/MacOS/Kalkune.arm64 $app/Contents/MacOS/Kalkune
tools/app_files.sh $app/Contents
# for the question about a newer build, and the mark of a build that may join the players: the run, its branch, its repository
# and its commit (game/core/app_update.gd; the commit is for the reports, game/net/report.gd). A build outside of GitHub has no mark: it asks nothing and stays alone.
if [[ -n "${GITHUB_RUN_ID:-}" ]]; then
  printf '{"run": %s, "ref": "%s", "repo": "%s", "sha": "%s"}\n' "$GITHUB_RUN_ID" "$GITHUB_REF_NAME" "$GITHUB_REPOSITORY" "$GITHUB_SHA" > $app/Contents/Resources/kalkune/version.json
fi
# the signature of this computer: an Apple chip starts nothing without one, and the files above are new in the app
codesign --force --sign - $app/Contents/MacOS/bun
codesign --force --sign - $app/Contents/Resources/kalkune/build/native/libk16sound.dylib
codesign --force --sign - $app
codesign --verify --deep --strict $app
ditto -c -k --keepParent $app build/app/Kalkune.zip
du -sh $app build/app/Kalkune.zip
