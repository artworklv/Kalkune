#!/usr/bin/env bash
# The checks of a pull request. Each suite of the game has a process of its own, JOBS at a time. PART=2/3 runs only that part of the suites (GitHub).
# Godot ends with 0 after a script error, so the logs count too.
set -euo pipefail
cd "$(dirname "$0")/.."
PART=${PART:-1/1}
tools/models.mjs fresh
if [ "${PART%/*}" = 1 ]; then
  python3 tools/test_sectors.py
  python3 tools/test_war_sim.py
  (cd web && bun install --frozen-lockfile && bun test --timeout 60000 test/)
  (cd tools/mcp && bun install --frozen-lockfile && bun test --timeout 60000 test/)
fi
BAD='^[[:space:]]*(SCRIPT ERROR:|ERROR:|Parse Error:)'
rm -rf build/tests && mkdir -p build/tests
godot --headless --path game --import > build/import.log 2>&1 || { cat build/import.log; exit 1; }
if grep -E "$BAD" build/import.log; then exit 1; fi
tools/sound_lib.sh      # the echo of the player of the app (game/tests/test_sound.gd)

suite() {
  local log=build/tests/$1.log home; home=$(mktemp -d)      # no two suites write the same files of a player
  SECONDS=0
  # a suite that hangs gets a second try; the longest one needs 170 s on GitHub
  for try in 1 2; do
    XDG_DATA_HOME=$home timeout -k 10 300 godot --headless --path game --script res://tests/run.gd -- "$1" > "$log" 2>&1 && break
    [ $? = 124 ] && [ $try = 1 ] || break
    echo "$1 hangs after $SECONDS s, once more"
  done
  rm -rf "$home"
  if grep -Eq '^Results: [1-9][0-9]* passed, 0 failed' "$log" && ! grep -Eq "$BAD" "$log"; then
    echo "$1: $(grep '^Results' "$log"), $SECONDS s"
  else
    echo "$1 FAILED after $SECONDS s"; grep -E "$BAD|^Results" "$log" | head -40; tail -5 "$log"
    return 1
  fi
}
export -f suite; export BAD
# all suites run to the end; one that failed makes the check red
bun tools/suites.mjs "$PART" | xargs -P "${JOBS:-3}" -I{} bash -c 'suite {}'
echo "The part $PART is green."
